// Oyuncular, top ve direkler: hazır insan modeli (CC0, Quaternius) ile gerçek 3B çizim.
//
// Fizik ve hareket olduğu gibi kalır: şutçunun koşusu ve vuruşu, kalecinin plonjonu,
// barajın zıplaması hâlâ [buildHuman] kemikleriyle (kapsüllerle) hesaplanır. Burada o
// kemiklerin yönleri her karede hazır modelin iskeletine aktarılır ("yeniden hedefleme"):
// uyluk kemiği nereye bakıyorsa modelin uyluğu da oraya bakar. Top kemiklere hâlâ
// çarpar; ekranda görünen insan aynı duruştadır.
//
// Çizim flutter_scene ile (Flutter GPU; iOS'ta Metal, tarayıcıda WebGL2). Kamera oyunun
// kendi kamerasıyla birebir aynıdır (aynı yer, aynı yön, aynı kaydırılmış mercek), bu
// yüzden modeller tuvalde çizilen saha, kale ve gölgelerle tam üst üste oturur.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_scene/scene.dart' as fs;
import 'package:vector_math/vector_math.dart' as vm;

import '../physics/ball.dart';
import '../physics/body.dart';
import '../physics/camera.dart';
import '../physics/free_kick.dart' show Balloon;
import '../physics/vec3.dart';
import 'kit_texture.dart';
import 'scene3d.dart';

vm.Vector3 _v(Vec3 a) => vm.Vector3(a.x, a.y, a.z);

/// Oyunun kamerası, flutter_scene diliyle: yatay bakan iğne deliği kamera, görüntü
/// merkezi aşağı kaydırılmış (kale üstte, top altta görünsün diye).
class _GameCamera extends fs.PerspectiveCamera {
  final fs.CameraProjection _proj;
  _GameCamera(Camera c)
      : _proj = fs.OffAxisProjection(
          tanLeft: -c.width / 2 / c.focal,
          tanRight: c.width / 2 / c.focal,
          tanUp: c.principalY / c.focal,
          tanDown: (c.principalY - c.screenHeight) / c.focal,
          near: 0.25,
          far: 300,
        ),
        super(
          position: _v(c.pos),
          target: _v(c.pos) + vm.Vector3(c.sinYaw, 0, c.cosYaw),
          up: vm.Vector3(0, 1, 0),
        );

  @override
  fs.CameraProjection get projection => _proj;
}

/// Modelin bir eklemi: düğümü, dinlenme duruşundaki yerel ve dünya dönüşü, konumu.
class _Joint {
  final fs.Node node;
  final int parent; // listedeki ebeveyn sırası (−1: kök)
  final vm.Quaternion restLocal, restWorld;
  final vm.Vector3 restPos;
  _Joint(this.node, this.parent, this.restLocal, this.restWorld, this.restPos);
}

vm.Quaternion _rotOf(vm.Matrix4 m) {
  final r = m.getRotation();
  // Ölçekli olabilir: sütunları birim yap.
  for (var c = 0; c < 3; c++) {
    final col = r.getColumn(c)..normalize();
    r.setColumn(c, col);
  }
  return vm.Quaternion.fromRotation(r)..normalize();
}

/// [q] dönüşünü [v]'ye uygular. (vector_math'in Quaternion.rotated işlevi dönüşün tersini
/// uygular; matris kullanılır.)
vm.Vector3 _rot(vm.Quaternion q, vm.Vector3 v) => q.asRotationMatrix().transformed(v);

/// Sağ, yukarı ve yüz yönlerinden bir dönüş (sütunlar: sağ, yukarı, yüz).
vm.Quaternion _frame(vm.Vector3 right, vm.Vector3 up) {
  final r = right.normalized();
  final u = (up - r * up.dot(r))..normalize();
  // Sağ-el üçlüsü (sağ, yukarı, sağ×yukarı): gerçek bir dönüş. (yukarı×sağ aynalı olurdu.)
  final f = r.cross(u)..normalize();
  return vm.Quaternion.fromRotation(vm.Matrix3.columns(r, u, f))..normalize();
}

/// Sahnedeki bir insan: modelin kopyası, saçı ve iskeleti.
class _Person {
  final fs.Node holder = fs.Node();
  final fs.Node model;
  final List<_Joint> joints = [];
  final Map<String, int> index = {};
  late final vm.Quaternion restFrame;

  /// Uzuv eşlemesi: model eklemi → (oyundaki kemik sırası, uzvun ucundaki eklem).
  late final Map<String, (int, String)> limbs;
  late final double legLen;
  late final vm.Vector3 hipMid0;

  /// Dinlenme duruşunda kalçanın ayak ucundan yüksekliği (holder uzayında).
  late final double hipHeight;

  /// İskeletin taban uzayı (glTF dosyasının kendi ekseni). İçe aktarma modelin üstüne bir
  /// ayna (ön-arka ekseni ters) koyar; aynalı bir dönüş dördey (kuaterniyon) olamaz, bu
  /// yüzden bütün hesap bu taban uzayında yapılır. [base]: holder → taban dönüşümü.
  late final vm.Matrix4 base;
  late final vm.Matrix3 _toBase;

  /// Saçın kafa kemiğine göre yerel yeri (dinlenme duruşunda ölçülür).
  late final vm.Matrix4 hairLocal;

  /// Kaşların özgün dokusu (malzeme her görünüşte yeniden kurulur).
  fs.TextureSource? browTex;
  String lookKey = '';
  bool ready = false;

  /// Modelin eklem adları (insan modelinin adlarından farklıysa): oyun adı → model adı.
  final Map<String, String> names;
  late final Map<String, String> _canon; // model adı → oyun adı
  String n(String c) => names[c] ?? c;

  _Person(this.model, {this.names = const {}}) {
    _canon = {for (final e in names.entries) e.value: e.key};
    holder.add(model);
    final rootJoint = model.getChildByName(n('root')) ?? model.getChildByName(n('pelvis'))!;
    final baseNode = rootJoint.parent ?? model;
    base = baseNode.globalTransform.clone();
    final baseInv = vm.Matrix4.inverted(base);
    _toBase = vm.Matrix3.copy(base.getRotation())..invert();
    final head = model.getChildByName(n('Head'))!;
    hairLocal = vm.Matrix4.inverted(head.globalTransform) * model.globalTransform;
    void walk(fs.Node n, int parent) {
      final i = joints.length;
      final g = baseInv * n.globalTransform;
      joints.add(_Joint(n, parent, _rotOf(n.localTransform), _rotOf(g), g.getTranslation()));
      if (n.name.isNotEmpty) index[n.name] = i;
      for (final c in n.children) {
        walk(c, i);
      }
    }

    for (final c in baseNode.children) {
      walk(c, -1);
    }
    vm.Vector3 p(String c) => joints[index[n(c)]!].restPos;
    // Modelin önü: ayak bileğinden parmak köküne (içe aktarma ekseni çevirebilir; ölçülür).
    final up = vm.Vector3(0, 1, 0);
    // Önü: varsayılan olarak ayak bileğinden parmağa; modelde 'fwd_a' → 'fwd_b' verildiyse o
    // (ör. ayının arka ayağı yana dönük: önü baştan çeneye doğru ölçülür).
    final fwd = (names.containsKey('fwd_a') ? p('fwd_b') - p('fwd_a') : p('ball_l') - p('foot_l'))..y = 0;
    fwd.normalize();
    // Oyundaki "yan" kuralı: yukarı × yan = yüz. Modelde aynı kurala uyan yan yönü:
    final right = fwd.cross(up)..normalize();
    restFrame = _frame(right, up);
    // Oyundaki +yan tarafındaki kemikler (6–8, 12–14) modelde o tarafta kalan uzva gider.
    final plus = (p('thigh_r') - p('thigh_l')).dot(right) > 0 ? 'r' : 'l';
    final minus = plus == 'r' ? 'l' : 'r';
    limbs = {
      for (final (c, i, end) in [
        ('upperarm_$minus', 3, 'lowerarm_$minus'), ('lowerarm_$minus', 4, 'hand_$minus'),
        ('upperarm_$plus', 6, 'lowerarm_$plus'), ('lowerarm_$plus', 7, 'hand_$plus'),
        ('thigh_$minus', 9, 'calf_$minus'), ('calf_$minus', 10, 'foot_$minus'),
        ('foot_$minus', 11, 'ball_$minus'),
        ('thigh_$plus', 12, 'calf_$plus'), ('calf_$plus', 13, 'foot_$plus'),
        ('foot_$plus', 14, 'ball_$plus'),
      ])
        c: (i, n(end)),
    };
    // Bacak boyu holder uzayında (tabanın ölçeği dahil).
    vm.Vector3 h(String c) => base.transformed3(p(c));
    legLen = (h('calf_l') - h('thigh_l')).length + (h('foot_l') - h('calf_l')).length;
    hipMid0 = (p('thigh_l') + p('thigh_r')) * 0.5;
    hipHeight = h('thigh_l').y - math.min(h('ball_l').y, h('foot_l').y);
    final hp = names['head_parent'];
    if (hp != null) {
      _headFollow = (model.getChildByName(hp)!, head,
          vm.Matrix4.inverted(model.getChildByName(hp)!.globalTransform) * head.globalTransform);
    }
  }

  /// Baş kemiği boyna bağlı olmayan modellerde: (boyun, baş, başın boyna göre yeri).
  (fs.Node, fs.Node, vm.Matrix4)? _headFollow;

  _Joint j(String c) => joints[index[n(c)]!];

  /// Oyunun kemiklerini ([buildHuman] sırası) modele aktarır.
  void pose(List<Bone> bones) {
    // Oyunun yönleri taban uzayına çevrilir.
    vm.Vector3 toBase(vm.Vector3 d) => _toBase.transformed(d)..normalize();
    final up = toBase(vm.Vector3(0, 1, 0));
    vm.Vector3 dir(int i) {
      final d = _v(bones[i].b - bones[i].a);
      return d.length2 < 1e-12 ? up : toBase(d);
    }

    final restInv = restFrame.conjugated();
    // Leğen: kalça çizgisi (yana yatış ve dönüş); göğüs: gövde ve omuz çizgisi (öne eğilme
    // dahil); baş: başın ekseni.
    final dPelvis = _frame(dir(16), up) * restInv;
    final dChest = _frame(dir(15), dir(0)) * restInv;
    final dHead = _frame(dir(15), dir(2)) * restInv;

    vm.Quaternion slerp(vm.Quaternion a, vm.Quaternion b, double t) {
      // Kısa yoldan ara dönüş.
      var bb = b;
      if (a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w < 0) bb = -b;
      final q = vm.Quaternion(a.x + (bb.x - a.x) * t, a.y + (bb.y - a.y) * t, a.z + (bb.z - a.z) * t,
          a.w + (bb.w - a.w) * t);
      return q..normalize();
    }

    // Uzuvlar ([limbs]): kemiğin yönünü hedef yöne çeviren en kısa dönüş.

    final world = List<vm.Quaternion>.filled(joints.length, vm.Quaternion.identity());
    for (var i = 0; i < joints.length; i++) {
      final jt = joints[i];
      final pw = jt.parent < 0 ? vm.Quaternion.identity() : world[jt.parent];
      final name = _canon[jt.node.name] ?? jt.node.name;
      vm.Quaternion? q;
      switch (name) {
        case 'pelvis':
          q = dPelvis * jt.restWorld;
        case 'spine_01':
          q = slerp(dPelvis, dChest, 1 / 3) * jt.restWorld;
        case 'spine_02':
          q = slerp(dPelvis, dChest, 2 / 3) * jt.restWorld;
        case 'spine_03':
          q = dChest * jt.restWorld;
        case 'neck_01':
          q = slerp(dChest, dHead, 0.5) * jt.restWorld;
        case 'Head':
          q = dHead * jt.restWorld;
        default:
          final limb = limbs[name];
          if (limb != null) {
            final w0 = pw * jt.restLocal; // ebeveynle birlikte dönmüş hali
            final delta = w0 * jt.restWorld.conjugated();
            final restDir = (joints[index[limb.$2]!].restPos - jt.restPos)..normalize();
            final cur = _rot(delta, restDir);
            q = vm.Quaternion.fromTwoVectors(cur, dir(limb.$1)) * w0;
          }
      }
      if (q == null) {
        world[i] = pw * jt.restLocal;
      } else {
        world[i] = q..normalize();
jt.node.rotation = (pw.conjugated() * q)..normalize();
      }
    }

    // Boy ve yer: bacak boyu oyundaki bacağa eşit; kalça ortası oyundaki kalça ortasında.
    final ourLeg = (bones[9].b - bones[9].a).length + (bones[10].b - bones[10].a).length;
    // Ölçek: bacak boyundan; parmak ucunda duran modellerde (kertenkele) kalça yüksekliğinden.
    final double s;
    if (names['scale_by'] == 'hip') {
      final ground = math.min(bones[11].b.y, bones[14].b.y) - 0.04;
      s = ((bones[9].a.y + bones[12].a.y) / 2 - ground) / hipHeight;
    } else {
      s = ourLeg / legLen;
    }
    final pelvis = j('pelvis').restPos;
    final hipNow = pelvis + _rot(dPelvis, hipMid0 - pelvis);
    final target = _v((bones[9].a + bones[12].a) * 0.5);
    final t = target - base.transformed3(hipNow) * s;
    holder.localTransform = vm.Matrix4.compose(t, vm.Quaternion.identity(), vm.Vector3.all(s));
    final hf = _headFollow;
    if (hf != null) {
      final (neckNode, headNode, rel) = hf;
      headNode.localTransform =
          vm.Matrix4.inverted(headNode.parent!.globalTransform) * neckNode.globalTransform * rel;
    }
  }
}

/// Oyuncular, top ve direkler için 3B sahne.
class ScenePeople {
  final fs.Scene scene = fs.Scene();
  final fs.Node _base;
  final List<fs.Node> _hairs; // kısa, kazınmış, uzun, sakal
  final Map<String, _Person> _slots = {};
  final fs.Node _ball = fs.Node();
  final List<fs.Node> _posts = [];
  final List<fs.PhysicallyBasedMaterial> _postMats = [];
  final List<fs.Node> _balloonNodes = [];
  final List<fs.Node> _balloonStrings = [];
  final Map<int, fs.Texture2D> _ballTex = {};
  fs.PhysicallyBasedMaterial? _ballMat;

  /// Boss zürafa (hazır model, CC BY 4.0). Yüklenemezse null: eski çizim kullanılır.
  _Giraffe? _giraffe;
  bool _giraffeShown = false;

  /// Boss ayı kaleci (hazır model, CC BY 4.0): insan iskeletinin hareketi ayının
  /// iskeletine aktarılır (arka ayaklar bacak, ön ayaklar kol).
  _Person? _bear;
  bool _bearShown = false;

  /// Boss kertenkele adamlar (hazır model, CC BY 4.0): barajdaki her biri ayrı kopya.
  fs.Node? _lizardBase;
  final List<_Person> _lizards = [];
  final Set<int> _lizardsShown = {};

  /// Kertenkele adam modelinin eklem adları (3ds Max "Biped" iskeleti).
  static const _lizardNames = {
    'root': 'Bip001_01', 'pelvis': 'Bip001 Pelvis_02', 'spine_01': 'Bip001 Spine_03',
    'spine_02': 'Bip001 Spine1_04', 'spine_03': 'Bip001 Spine2_05', 'neck_01': 'Bip001 Neck_06',
    'Head': 'Bip001 Head_052', 'head_parent': 'Bip001 Neck1_07', 'scale_by': 'hip',
    'thigh_l': 'Bip001 L Thigh_034', 'calf_l': 'Bip001 L Calf_035', 'foot_l': 'Bip001 L Foot_036',
    'ball_l': 'Bip001 L Toe0_037',
    'thigh_r': 'Bip001 R Thigh_038', 'calf_r': 'Bip001 R Calf_039', 'foot_r': 'Bip001 R Foot_040',
    'ball_r': 'Bip001 R Toe0_041',
    'upperarm_l': 'Bip001 L UpperArm_09', 'lowerarm_l': 'Bip001 L Forearm_010', 'hand_l': 'Bip001 L Hand_011',
    'upperarm_r': 'Bip001 R UpperArm_022', 'lowerarm_r': 'Bip001 R Forearm_023',
    'hand_r': 'Bip001 R Hand_024',
  };

  /// Son boss trol kaleci (hazır model, CC BY 4.0; sopası kaldırıldı).
  _Person? _troll;
  bool _trollShown = false;

  /// Trol modelinin eklem adları.
  static const _trollNames = {
    'root': 'cave_troll_Hub001_05', 'pelvis': 'cave_troll_Hub001_05',
    'spine_01': 'cave_troll_Spine1_027', 'spine_02': 'cave_troll_Spine2_028',
    'spine_03': 'cave_troll_Spine3_029', 'neck_01': 'cave_troll_Spine2_066',
    'Head': 'cave_troll_Hub003_dnu_067',
    'thigh_l': 'cave_troll_LLeg1_06', 'calf_l': 'cave_troll_LLeg2_07', 'foot_l': 'cave_troll_LLegAnkle_08',
    'ball_l': 'cave_troll_LLegDigit21_011',
    'thigh_r': 'cave_troll_RLeg1_017', 'calf_r': 'cave_troll_RLeg2_018', 'foot_r': 'cave_troll_RLegAnkle_019',
    'ball_r': 'cave_troll_RLegDigit21_021',
    'upperarm_l': 'cave_troll_LArm1_032', 'lowerarm_l': '_033', 'hand_l': 'cave_troll_LArmPalm_035',
    'upperarm_r': 'cave_troll_RArm1_049', 'lowerarm_r': 'cave_troll_RArm21_050',
    'hand_r': 'cave_troll_RArmPalm_052',
  };

  /// Boss timsah kaleci (hazır model, CC BY 4.0): yere yatırılmış.
  _Croc? _croc;
  bool _crocShown = false;

  /// Ayı modelinin eklem adları (oyun adı → model adı).
  static const _bearNames = {
    'root': 'RigRoot_01', 'pelvis': 'RigPelvis_02', 'spine_01': 'RigSpine1_011',
    'spine_02': 'RigSpine2_012', 'spine_03': 'RigChest_013', 'neck_01': 'RigNeck1_019',
    'Head': 'RigHead_021', 'fwd_a': 'RigHead_021', 'fwd_b': 'RigJaw_022',
    'thigh_l': 'RigLBLeg1_03', 'calf_l': 'RigLBLeg2_04', 'foot_l': 'RigLBLegAnkle_05',
    'ball_l': 'RigLBLegDigit11_06',
    'thigh_r': 'RigRBLeg1_07', 'calf_r': 'RigRBLeg2_08', 'foot_r': 'RigRBLegAnkle_09',
    'ball_r': 'RigRBLegDigit11_010',
    'upperarm_l': 'RigLFLeg1_015', 'lowerarm_l': 'RigLFLeg2_016', 'hand_l': 'RigLFLegAnkle_017',
    'upperarm_r': 'RigRFLeg1_030', 'lowerarm_r': 'RigRFLeg2_031', 'hand_r': 'RigRFLegAnkle_032',
  };

  ScenePeople._(this._base, this._hairs);

  /// Modeli ve saçları yükler. Bu cihazda 3B çizim yoksa hata verir (oyun eski çizime döner).
  static Future<ScenePeople> load() async {
    await fs.Scene.initializeStaticResources();
    final base = await fs.loadScene('assets/models/player_male.glb');
    final hairs = [
      for (final h in const ['Hair_SimpleParted', 'Hair_Buzzed', 'Hair_Long', 'Hair_Beard'])
        await fs.loadScene('assets/models/hair/$h.glb'),
    ];
    final sp = ScenePeople._(base, hairs);
    sp._initBallAndPosts();
    try {
      final g = _Giraffe(await fs.loadScene('assets/models/animals/giraffe.glb'));
      sp.scene.add(g.holder);
      sp._giraffe = g;
    } catch (_) {
      // Zürafa modeli yoksa boss eski çizimle görünür.
    }
    try {
      final bm = await fs.loadScene('assets/models/animals/bear.glb');
      _brighten(bm, 1.8); // koyu tüyler kale arkasında kayboluyordu
      final b = _Person(bm, names: _bearNames);
      b.holder.visible = false;
      sp.scene.add(b.holder);
      sp._bear = b;
    } catch (_) {
      // Ayı modeli yoksa ayı kaleci eski çizimle (iri insan) görünür.
    }
    try {
      final tm = await fs.loadScene('assets/models/animals/troll.glb');
      _brighten(tm, 1.5);
      final t = _Person(tm, names: _trollNames);
      t.holder.visible = false;
      sp.scene.add(t.holder);
      sp._troll = t;
    } catch (_) {
      // Trol modeli yoksa trol kaleci eski çizimle (dev insan) görünür.
    }
    try {
      sp._lizardBase = await fs.loadScene('assets/models/animals/lizardman.glb');
    } catch (_) {
      // Kertenkele modeli yoksa baraj eski çizimle (iri insanlar) görünür.
    }
    try {
      final cm = await fs.loadScene('assets/models/animals/alligator.glb');
      _brighten(cm, 1.25);
      final c = _Croc(cm);
      c.holder.visible = false;
      sp.scene.add(c.holder);
      sp._croc = c;
    } catch (_) {
      // Timsah modeli yoksa kemikleri basit kapsüllerle çizilir.
    }
    return sp;
  }

  void _initBallAndPosts() {
    _ballMat = fs.PhysicallyBasedMaterial()
      ..roughnessFactor = 0.35
      ..metallicFactor = 0;
    _ball.mesh = fs.Mesh(fs.SphereGeometry(radius: BallPhysics.radius, segments: 28, rings: 16), _ballMat!);
    scene.add(_ball);
    for (var i = 0; i < 3; i++) {
      final mat = fs.PhysicallyBasedMaterial()
        ..baseColorFactor = vm.Vector4(0.95, 0.96, 0.97, 1)
        ..roughnessFactor = 0.25
        ..metallicFactor = 0;
      final n = fs.Node(
        mesh: fs.Mesh(fs.CylinderGeometry(bottomRadius: 1, topRadius: 1, height: 1, radialSegments: 20), mat),
      );
      _postMats.add(mat);
      _posts.add(n);
      scene.add(n);
    }
    // Balonlar şakası için balon havuzu (kullanılmayanlar gizli).
    for (var i = 0; i < 6; i++) {
      final c = _balloonColors[i];
      final n = fs.Node(
        mesh: fs.Mesh(
          fs.SphereGeometry(radius: 1, segments: 20, rings: 12),
          fs.PhysicallyBasedMaterial()
            ..baseColorFactor = vm.Vector4(c[0], c[1], c[2], 1)
            ..roughnessFactor = 0.2
            ..metallicFactor = 0,
        ),
      )..visible = false;
      _balloonNodes.add(n);
      scene.add(n);
      // Balonun ipi: incecik beyaz çubuk.
      final str = fs.Node(
        mesh: fs.Mesh(
          fs.CylinderGeometry(bottomRadius: 1, topRadius: 1, height: 1, radialSegments: 6),
          fs.PhysicallyBasedMaterial()
            ..baseColorFactor = vm.Vector4(0.95, 0.95, 0.95, 1)
            ..roughnessFactor = 0.6
            ..metallicFactor = 0,
        ),
      )..visible = false;
      _balloonStrings.add(str);
      scene.add(str);
    }
  }

  /// [slot] (ör. 'kicker', 'keeper', 'wall2') için [look] görünüşlü kişiyi hazırlar.
  /// Doku arka planda üretilir; hazır olana dek [has] false döner (eski çizim kullanılır).
  /// [number] formanın sırt numarası.
  Future<void> prepare(String slot, Look look, {int texSize = 512, int? number}) async {
    final key = '${_lookKey(look)}-$number';
    var p = _slots[slot];
    if (p != null && p.lookKey == key) return;
    p ??= _slots[slot] = _newPerson();
    p.lookKey = key;
    p.ready = false;
    final light = look.skin.computeLuminance() > 0.33;
    final (px, size) = await KitTexture.build(look.kit, look.boots,
        skinAsset: light ? 'assets/models/skin_male_light.png' : 'assets/models/skin_male_dark.png',
        size: texSize,
        keeper: look.keeper);
    if (p.lookKey != key) return; // bu arada başka bir görünüş istendi
    final tex = fs.Texture2D.fromPixels(px, size, size);
    for (final prim in p.model.getChildByName('SuperHero_Male')?.mesh?.primitives ?? const <fs.MeshPrimitive>[]) {
      prim.material = fs.PhysicallyBasedMaterial(baseColorTexture: tex)
        ..roughnessFactor = 0.75
        ..metallicFactor = 0;
    }
    // Bol formanın gövdesi ve kolları: takım rengi ve sırt numarası.
    final (spx, ss) = KitTexture.shirtPanel(look.kit, number: number);
    final shirtTex = fs.Texture2D.fromPixels(spx, ss, ss);
    for (final prim in p.model.getChildByName('KitShirt')?.mesh?.primitives ?? const <fs.MeshPrimitive>[]) {
      prim.material = fs.PhysicallyBasedMaterial(baseColorTexture: shirtTex)
        ..roughnessFactor = 0.9
        ..metallicFactor = 0;
    }
    // Yaka, şort ve krampon katmanı (tools/kitcloth.dart): şerit doku, mat kumaş.
    final (cpx, cw, ch) = KitTexture.cloth(look.kit, look.boots, keeper: look.keeper);
    final clothTex = fs.Texture2D.fromPixels(cpx, cw, ch);
    final kit = p.model.getChildByName('Kit');
    for (final prim in kit?.mesh?.primitives ?? const <fs.MeshPrimitive>[]) {
      prim.material = fs.PhysicallyBasedMaterial(baseColorTexture: clothTex)
        ..roughnessFactor = 0.9
        ..metallicFactor = 0;
    }
    _setHair(p, look);
    p.ready = true;
  }

  String _lookKey(Look l) => '${l.kit.shirt.toARGB32()}-${l.kit.shorts.toARGB32()}-${l.kit.socks.toARGB32()}-'
      '${l.skin.toARGB32()}-${l.hair.toARGB32()}-${l.hairStyle.index}-${l.facialHair.index}-'
      '${l.boots.toARGB32()}-${l.keeper}';

  _Person _newPerson() {
    final p = _Person(_base.clone());
    p.holder.visible = false;
    scene.add(p.holder);
    return p;
  }

  /// Koyu hayvan modellerini aydınlatır (dokunun rengini [k] kat çarpar).
  static void _brighten(fs.Node root, double k) {
    for (final pr in root.mesh?.primitives ?? const <fs.MeshPrimitive>[]) {
      final m = pr.material;
      if (m is fs.PhysicallyBasedMaterial) {
        final f = m.baseColorFactor;
        m.baseColorFactor = vm.Vector4(f.x * k, f.y * k, f.z * k, f.w);
      }
    }
    for (final c in root.children) {
      _brighten(c, k);
    }
  }

  void _setHair(_Person p, Look look) {
    final head = p.j('Head').node;
    for (final c in [...head.children]) {
      if (c.name.startsWith('saç:')) head.remove(c);
    }
    final styles = <int>[
      ...switch (look.hairStyle) {
        HairStyle.bald => const <int>[],
        HairStyle.buzz || HairStyle.mohawk => const [1],
        HairStyle.long => const [2],
        _ => const [0],
      },
      if (look.facialHair == FacialHair.beard || look.facialHair == FacialHair.goatee) 3,
    ];
    // Saç modelleri dinlenme duruşunda modelin yerinde durur: kafa kemiğine göre yerel konum.
    final c = look.hair;
    // Kaşlar: dokusu gri gelir (beyaz görünür), kişinin saç rengiyle boyanır.
    for (final pr in p.model.getChildByName('Eyebrows')?.mesh?.primitives ?? const <fs.MeshPrimitive>[]) {
      final m = pr.material;
      p.browTex ??= m is fs.PhysicallyBasedMaterial ? m.baseColorTexture : null;
      pr.material = fs.PhysicallyBasedMaterial(baseColorTexture: p.browTex)
        ..baseColorFactor = vm.Vector4(c.r * 1.6, c.g * 1.6, c.b * 1.6, 1)
        ..roughnessFactor = 0.9
        ..metallicFactor = 0;
    }
    for (final s in styles) {
      final hn = _hairs[s].clone()..name = 'saç:$s';
      void tint(fs.Node n) {
        for (final pr in n.mesh?.primitives ?? const <fs.MeshPrimitive>[]) {
          final m = pr.material;
          if (m is fs.PhysicallyBasedMaterial) {
            // Saç dokusu gri: kişinin saç rengiyle boyanır (her kopyaya ayrı malzeme).
            pr.material = fs.PhysicallyBasedMaterial(baseColorTexture: m.baseColorTexture)
              ..baseColorFactor = vm.Vector4(c.r * 2.2, c.g * 2.2, c.b * 2.2, 1)
              ..roughnessFactor = 0.8
              ..metallicFactor = 0;
          }
        }
        n.children.forEach(tint);
      }

      tint(hn);
      hn.localTransform = p.hairLocal.clone();
      head.add(hn);
    }
  }

  /// Bu kare için [slot] çizilsin mi? Hazırsa duruşu aktarır ve true döner.
  bool show(String slot, List<Bone> bones) {
    final p = _slots[slot];
    if (p == null || !p.ready || bones.length < 17) return false;
    p.pose(bones);
    p.holder.visible = true;
    _shown.add(slot);
    return true;
  }

  final Set<String> _shown = {};

  /// Bu kare barajdaki [i]. kertenkele adamı [bones] duruşunda çizer. Model yoksa false.
  bool lizard(int i, List<Bone> bones) {
    final base = _lizardBase;
    if (base == null || bones.length < 17) return false;
    while (_lizards.length <= i) {
      final p = _Person(base.clone(), names: _lizardNames);
      p.holder.visible = false;
      scene.add(p.holder);
      _lizards.add(p);
    }
    _lizards[i].pose(bones);
    _lizardsShown.add(i);
    return true;
  }

  /// Bu kare trol kaleciyi [bones] duruşunda çizer. Model yoksa false.
  bool troll(List<Bone> bones) {
    final t = _troll;
    if (t == null || bones.length < 17) return false;
    t.pose(bones);
    _trollShown = true;
    return true;
  }

  /// Bu kare timsah kaleciyi çizer ([CrocKeeper] durumu). Model yoksa false.
  bool croc(Vec3 pelvis, double dir, double lift, double mouth, double sway) {
    final c = _croc;
    if (c == null) return false;
    c.pose(pelvis, dir, lift, mouth, sway);
    _crocShown = true;
    return true;
  }

  /// Bu kare ayı kaleciyi [bones] (ayı orantılı [buildHuman]) duruşunda çizer. Model yoksa false.
  bool bear(List<Bone> bones) {
    final b = _bear;
    if (b == null || bones.length < 17) return false;
    b.pose(bones);
    _bearShown = true;
    return true;
  }

  /// Bu kare zürafayı [bones] (buildGiraffe) duruşunda çizer. Model yoksa false.
  bool giraffe(List<Bone> bones) {
    final g = _giraffe;
    if (g == null || bones.length < 15) return false;
    g.pose(bones);
    _giraffeShown = true;
    return true;
  }

  /// Topu çizer: tasarımın dokusu, dönüşü ve adrenalin rengi.
  void ball(Vec3 pos, double spin, double roll, BallDesign design, int designIndex, {bool fire = false, double scale = 1}) {
    final tex = _ballTex[designIndex] ??= _makeBallTexture(design);
    final m = _ballMat!;
    if (!identical(m.baseColorTexture, tex)) m.baseColorTexture = tex;
    m.baseColorFactor = fire ? vm.Vector4(1, 0.8, 0.62, 1) : vm.Vector4(1, 1, 1, 1);
    m.roughnessFactor = 1 - design.gloss * 0.7;
    // drawBall'daki dönüşün tersi: dünya yönü → topun yerel yönü A; düğüm A⁻¹ ile döner.
    final cs = math.cos(spin), ss = math.sin(spin), cr = math.cos(roll), sr = math.sin(roll);
    // Sütun sütun (drawBall'daki local() ile aynı dönüş).
    final a = vm.Matrix3.zero()..setValues(
      cs, -sr * ss, cr * ss, // 1. sütun: A·(1,0,0) = (cs, −sr·ss, cr·ss)
      0, cr, sr, //            2. sütun: A·(0,1,0) = (0, cr, sr)
      -ss, -sr * cs, cr * cs, // 3. sütun: A·(0,0,1) = (−ss, −sr·cs, cr·cs)
    );
    final rot = vm.Quaternion.fromRotation(a.transposed())..normalize();
    _ball.localTransform = vm.Matrix4.compose(_v(pos), rot, vm.Vector3.all(scale));
  }

  fs.Texture2D _makeBallTexture(BallDesign d) {
    const w = 256, h = 128;
    final px = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      final lat = math.pi * (y + 0.5) / h;
      for (var x = 0; x < w; x++) {
        final lon = 2 * math.pi * (x + 0.5) / w;
        // SphereGeometry'nin doku düzeni: u = boylam, v = enlem.
        final n = Vec3(math.sin(lat) * math.cos(lon), math.cos(lat), math.sin(lat) * math.sin(lon));
        final c = d.paint(n);
        final o = (y * w + x) * 4;
        px[o] = (c.r * 255).round();
        px[o + 1] = (c.g * 255).round();
        px[o + 2] = (c.b * 255).round();
        px[o + 3] = 255;
      }
    }
    return fs.Texture2D.fromPixels(px, w, h);
  }

  /// Direkler (titreme dahil, kemik olarak verilir).
  static const _balloonColors = [
    [0.90, 0.22, 0.21], [0.99, 0.85, 0.21], [0.12, 0.53, 0.90],
    [0.26, 0.63, 0.28], [0.93, 0.25, 0.48], [0.98, 0.55, 0.0],
  ];

  /// Balonlar şakası: patlamamış balonlar çizilir, patlayanlar gizlenir.
  void balloons(List<Balloon> list, double t) {
    for (var i = 0; i < _balloonNodes.length; i++) {
      final n = _balloonNodes[i];
      if (i >= list.length || list[i].popped) {
        n.visible = false;
        _balloonStrings[i].visible = false;
        continue;
      }
      final b = list[i];
      n.visible = true;
      n.localTransform = vm.Matrix4.compose(
          _v(b.at(t)), vm.Quaternion.identity(), vm.Vector3(b.radius * 0.9, b.radius * 1.1, b.radius * 0.9));
      // İp: balonun altından 0,9 m aşağı.
      final p = b.at(t);
      final bottom = p.y - b.radius * 1.1;
      _balloonStrings[i]
        ..visible = true
        ..localTransform = vm.Matrix4.compose(
            _v(Vec3(p.x, bottom - 0.45, p.z)), vm.Quaternion.identity(), vm.Vector3(0.014, 0.9, 0.014));
      final m = n.mesh!.primitives.first.material as fs.PhysicallyBasedMaterial;
      final c = _balloonColors[b.colorIndex % _balloonColors.length];
      m.baseColorFactor = vm.Vector4(c[0], c[1], c[2], 1);
    }
  }

  void posts(List<Bone> posts, {bool rubber = false}) {
    for (final m in _postMats) {
      m.baseColorFactor = rubber ? vm.Vector4(1, 0.35, 0.62, 1) : vm.Vector4(0.95, 0.96, 0.97, 1);
    }
    for (var i = 0; i < _posts.length && i < posts.length; i++) {
      final p = posts[i];
      final d = _v(p.b - p.a);
      final len = d.length;
      final rot = vm.Quaternion.fromTwoVectors(vm.Vector3(0, 1, 0), d.normalized());
      _posts[i].localTransform =
          vm.Matrix4.compose(_v((p.a + p.b) * 0.5), rot, vm.Vector3(p.r, len + p.r * 2, p.r));
    }
  }

  /// Sahneyi oyunun kamerasıyla tuvale çizer. Bu karede [show] edilmeyenler gizlenir.
  void render(ui.Canvas canvas, Camera cam) {
    for (final e in _slots.entries) {
      e.value.holder.visible = _shown.contains(e.key);
    }
    _shown.clear();
    _giraffe?.holder.visible = _giraffeShown;
    _giraffeShown = false;
    _bear?.holder.visible = _bearShown;
    _bearShown = false;
    _croc?.holder.visible = _crocShown;
    _crocShown = false;
    _troll?.holder.visible = _trollShown;
    _trollShown = false;
    for (var i = 0; i < _lizards.length; i++) {
      _lizards[i].holder.visible = _lizardsShown.contains(i);
    }
    _lizardsShown.clear();
    scene.render(_GameCamera(cam), canvas,
        viewport: ui.Rect.fromLTWH(0, 0, cam.width, cam.screenHeight));
  }
}

/// Boss zürafa: hazır model ([buildGiraffe] kemiklerinin yerine ve duruşuna oturur).
///
/// Model bütün olarak yerleştirilir: toynakların ortası fizik zürafanın toynaklarının
/// ortasına, burnu fizik zürafanın baktığı yöne, başı fizik başın yüksekliğine. Boyun
/// kökü, fizik boynun yönüne döndürülür (salınma, gol yiyince boyun düşmesi).
class _Giraffe {
  final fs.Node holder = fs.Node();
  final fs.Node model;
  final fs.Node? _neck;
  late final vm.Quaternion _neckParentRestInv, _neckRestWorld;
  late final vm.Vector3 _hoofMid, _neckDir;
  late final double _forwardAngle, _legTop;

  _Giraffe(this.model) : _neck = model.getChildByName('Bone.030_Armature') {
    holder.add(model);
    void hide(fs.Node n) {
      if (n.name.startsWith('Circle')) n.visible = false; // altındaki gölge diski
      n.children.forEach(hide);
    }

    hide(model);
    vm.Vector3 at(String name) => model.getChildByName(name)?.globalTransform.getTranslation() ?? vm.Vector3.zero();
    final front = (at('Bone.019_Armature') + at('Bone.022_Armature'))..scale(0.5);
    final back = (at('Bone.025_Armature') + at('Bone.028_Armature'))..scale(0.5);
    _hoofMid = (front + back)..scale(0.5);
    _hoofMid.y = math.min(front.y, back.y);
    final fwd = front - back;
    _forwardAngle = math.atan2(fwd.x, fwd.z);
    _legTop = at('Bone.017_Armature').y - _hoofMid.y; // ön bacak üstü (omuz)
    final neck = _neck;
    final tip = at('Bone.034_Armature');
    if (neck != null) {
      _neckDir = (tip - neck.globalTransform.getTranslation())..normalize();
      _neckRestWorld = _rotOf(neck.globalTransform);
      _neckParentRestInv = (neck.parent == null ? vm.Quaternion.identity() : _rotOf(neck.parent!.globalTransform))
        ..inverse();
    } else {
      _neckDir = vm.Vector3(0, 1, 0);
      _neckRestWorld = vm.Quaternion.identity();
      _neckParentRestInv = vm.Quaternion.identity();
    }
  }

  void pose(List<Bone> b) {
    // buildGiraffe sırası: 4 bacak × (uyluk, incik, toynak), gövde (sağrı → göğüs), kuşak,
    // boyun, kafatası…
    final hooves = [b[2].a, b[5].a, b[8].a, b[11].a];
    var mid = Vec3.zero;
    for (final h in hooves) {
      mid = mid + h;
    }
    mid = mid * 0.25;
    final ground = hooves.map((h) => h.y).reduce(math.min) - 0.045;
    final body = b[12].b - b[12].a; // sağrı → göğüs: zürafanın önü
    final yaw = math.atan2(body.x, body.z) - _forwardAngle;
    // Ölçek ön bacak boyundan: bacaklar ve gövde fizikle aynı boyda (baş boyunla hizalanır).
    final scale = (b[0].a.y - ground) / _legTop;
    final rot = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), yaw);
    final base = vm.Matrix4.compose(vm.Vector3(mid.x, ground, mid.z), rot, vm.Vector3.all(scale));
    holder.localTransform = base * vm.Matrix4.translation(-_hoofMid);

    // Boyun: dinlenme yönünden fizik boynun yönüne en kısa dönüş (model uzayında).
    final neck = _neck;
    if (neck != null) {
      final d = _v(b[14].b - b[14].a)..normalize();
      final dLocal = _rot(rot.conjugated(), d)..normalize();
      final swing = vm.Quaternion.fromTwoVectors(_neckDir, dLocal);
      neck.rotation = _neckParentRestInv * swing * _neckRestWorld;
    }
  }
}

/// Boss timsah kaleci: ayakta duran hazır modeli ([CrocKeeper] kemiklerine göre) yere yatırır.
///
/// Modelin kemik yapısı dört ayaklı bir timsahınki: omurga ileriye, kuyruk geriye, bacaklar
/// yana-aşağı yönlendirilir; boyun ve baş fizik başın kalkışı kadar yukarı döner, çene açılır.
/// Hesap modelin taban uzayında yapılır (içe aktarmadaki aynalama yüzünden; bkz. [_Person]).
class _Croc {
  final fs.Node holder = fs.Node();
  final fs.Node model;
  final List<_Joint> joints = [];
  final Map<String, int> index = {};
  late final vm.Matrix4 base;
  late final vm.Vector3 _pelvisHolder;
  late final double _fwdAngle;
  late final vm.Vector3 _fB, _uB, _lB; // ön, yukarı, sol (L) yönleri taban uzayında
  fs.Node? _jaw;
  late final vm.Quaternion _jawRest;

  _Croc(this.model) {
    holder.add(model);
    final root = model.getChildByName('_rootJoint')!;
    final baseNode = root.parent ?? model;
    base = baseNode.globalTransform.clone();
    final baseInv = vm.Matrix4.inverted(base);
    void walk(fs.Node n, int parent) {
      final i = joints.length;
      final g = baseInv * n.globalTransform;
      joints.add(_Joint(n, parent, _rotOf(n.localTransform), _rotOf(g), g.getTranslation()));
      if (n.name.isNotEmpty) index[n.name] = i;
      for (final c in n.children) {
        walk(c, i);
      }
    }

    walk(root, -1);
    _pelvisHolder = base.transformed3(joints[index['b_pelvis_04']!].restPos);
    // Yönler holder (sahne) uzayında ölçülür: yukarı +y; ön = boyundan başa; sol = omurgadan sol ön bacağa.
    vm.Vector3 h(String n) => base.transformed3(joints[index[n]!].restPos);
    final fH = (h('b_head_010') - h('b_neck_2_09'))..y = 0;
    fH.normalize();
    final lH = (h('b_L_front_leg_1_018') - h('b_spine_3_07'))..y = 0;
    lH.normalize();
    _fwdAngle = math.atan2(fH.x, fH.z);
    final toBase = vm.Matrix3.copy(base.getRotation())..invert();
    _fB = toBase.transformed(fH)..normalize();
    _uB = toBase.transformed(vm.Vector3(0, 1, 0))..normalize();
    _lB = toBase.transformed(lH)..normalize();
    _jaw = model.getChildByName('b_jaw_011');
    _jawRest = _jaw == null ? vm.Quaternion.identity() : _rotOf(_jaw!.localTransform);
  }

  /// [pelvis] leğenin dünya konumu, [dir] başın yönü (±x), [lift] baş kalkışı, [mouth] ağız.
  void pose(Vec3 pelvis, double dir, double lift, double mouth, double sway) {
    final f = _fB;
    vm.Vector3 d(double fw, double up, double side) => (_fB * fw + _uB * up + _lB * side)..normalize();
    final th = lift * 0.95;
    final targets = <String, (String, vm.Vector3)>{
      'b_pelvis_04': ('b_spine_1_05', f),
      'b_spine_1_05': ('b_spine_2_06', f),
      'b_spine_2_06': ('b_spine_3_07', f),
      'b_spine_3_07': ('b_neck_1_08', d(1, 0.06, 0)),
      'b_neck_1_08': ('b_neck_2_09', d(math.cos(th * 0.6), math.sin(th * 0.6), 0)),
      'b_neck_2_09': ('b_head_010', d(math.cos(th), math.sin(th), 0)),
      for (var t = 1; t <= 8; t++)
        'b_tail_0${t}_0${28 + t}': ('b_tail_0${t + 1}_0${29 + t}', d(-1, -0.04 * t, 0.06 * sway * t)),
      for (final (s, n1, n2, n3, n4) in const [
        (1.0, 'b_L_back_leg_1_025', 'b_L_back_leg_2_026', 'b_L_back_foot_027', 'b_L_back_toe_028'),
        (-1.0, 'b_R_back_leg_1_00', 'b_R_back_leg_2_022', 'b_R_back_foot_023', 'b_R_back_toe_024'),
      ]) ...{
        n1: (n2, d(-0.2, -0.45, 0.75 * s)),
        n2: (n3, d(0, -0.9, 0.2 * s)),
        n3: (n4, d(0.6, -0.1, 0.4 * s)),
      },
      for (final (s, n1, n2, n3, n4) in const [
        (1.0, 'b_L_front_leg_1_018', 'b_L_front_leg_2_019', 'b_L_front_foot_020', 'b_L_front_toe_021'),
        (-1.0, 'b_R_front_leg_1_013', 'b_R_front_leg_2_014', 'b_R_front_foot_015', 'b_R_front_toe_016'),
      ]) ...{
        n1: (n2, d(0.1, -0.5, 0.7 * s)),
        n2: (n3, d(0, -0.9, 0.15 * s)),
        n3: (n4, d(0.5, -0.1, 0.5 * s)),
      },
    };
    final world = List<vm.Quaternion>.filled(joints.length, vm.Quaternion.identity());
    for (var i = 0; i < joints.length; i++) {
      final jt = joints[i];
      final pw = jt.parent < 0 ? vm.Quaternion.identity() : world[jt.parent];
      final w0 = pw * jt.restLocal;
      final t = targets[jt.node.name];
      final ci = t == null ? null : index[t.$1];
      if (t == null || ci == null) {
        world[i] = w0;
        continue;
      }
      final delta = w0 * jt.restWorld.conjugated();
      final restDir = (joints[ci].restPos - jt.restPos)..normalize();
      final cur = _rot(delta, restDir);
      final q = (vm.Quaternion.fromTwoVectors(cur, t.$2) * w0)..normalize();
      world[i] = q;
      jt.node.rotation = (pw.conjugated() * q)..normalize();
    }
    // Çene: yerel ekseni etrafında açılır.
    // Modelin dinlenme duruşunda ağız açık: + açı kapatır. 0 kapalı … 1 sonuna kadar açık.
    _jaw?.rotation = _jawRest * vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), 0.5 - mouth * 0.8);

    final yaw = math.atan2(dir, 0) - _fwdAngle;
    holder.localTransform = vm.Matrix4.compose(_v(pelvis), vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), yaw),
            vm.Vector3.all(1)) *
        vm.Matrix4.translation(-_pelvisHolder);
  }
}
