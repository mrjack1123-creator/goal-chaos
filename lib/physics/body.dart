import 'dart:math' as math;

import 'vec3.dart';

/// Bir vücut parçasının türü: hem çizimde rengini, hem de oyundaki
/// anlamını (eldiven, baş…) belirler.
enum Part {
  torso,
  neck,
  head,
  upperArm,
  forearm,
  hand,
  thigh,
  shin,
  foot,
  // Zürafa
  hide,
  horn,
  snout,
  band,
  hair,
  eye,
  pupil,
  brow,
  mouth,
  tongue,
  mane,
  hoof,
}

/// Kemik: iki uç noktası ve yarıçapı olan bir kapsül (a == b ise küre).
/// Hem fizik çarpışması hem de 3B çizim bu kapsülü kullanır;
/// bu yüzden ekranda gördüğün şey, topun çarptığı şeyin ta kendisidir.
class Bone {
  final Vec3 a, b;

  /// [a] ucundaki yarıçap.
  final double r;

  /// [b] ucundaki yarıçap (incelen uzuvlar için; verilmezse [r]).
  final double rb;

  /// Önden arkaya basıklık (1 = yuvarlak, 0.65 = göğüs gibi yassı). Dünya z ekseninde.
  final double flat;

  final Part part;

  /// Yalnızca görünüş için (burun, kulak): çarpışmaya ve gölgeye katılmaz.
  final bool cosmetic;

  /// Uç noktaların hızı (m/sn). Hareket eden kaleci eli topu iter.
  final Vec3 va, vb;

  const Bone(this.a, this.b, this.r, this.part,
      {double? rb, this.flat = 1, this.cosmetic = false, this.va = Vec3.zero, this.vb = Vec3.zero})
      : rb = rb ?? r;

  Bone withVelocity(Vec3 va, Vec3 vb) =>
      Bone(a, b, r, part, rb: rb, flat: flat, cosmetic: cosmetic, va: va, vb: vb);

  Bone shifted(Vec3 d) => Bone(a + d, b + d, r, part, rb: rb, flat: flat, cosmetic: cosmetic);

  double radiusAt(double t) => r + (rb - r) * t;
}

/// Topla bir kemik arasındaki temas.
class Contact {
  /// Kemikten topa doğru birim yön.
  final Vec3 normal;
  final double depth;

  /// Temas noktasındaki kemik hızı.
  final Vec3 colliderVelocity;
  final Bone bone;
  const Contact(this.normal, this.depth, this.colliderVelocity, this.bone);
}

/// [p] merkezli, [radius] yarıçaplı küre bu kemiğe değiyor mu?
Contact? sphereVsBone(Vec3 p, double radius, Bone bone) {
  if (bone.cosmetic) return null;
  final ab = bone.b - bone.a;
  final len2 = ab.lengthSquared;
  final t = len2 < 1e-12 ? 0.0 : ((p - bone.a).dot(ab) / len2).clamp(0.0, 1.0);
  final q = bone.a + ab * t;
  final d = p - q;
  final rr = bone.radiusAt(t);
  final reach = radius + rr;
  // Yassı kemik: derinlik ekseninde yarıçap rr*flat; topla birlikte şişirilmiş elips.
  final k = reach / (rr * bone.flat + radius);
  final scaled = Vec3(d.x, d.y, d.z * k);
  final dist = scaled.length;
  if (dist >= reach) return null;
  final grad = Vec3(d.x, d.y, d.z * k * k);
  final n = dist < 1e-9 ? const Vec3(0, 0, -1) : grad.normalized;
  return Contact(n, (reach - dist) / math.max(1, k), bone.va.lerp(bone.vb, t), bone);
}

/// Kemiklerden oluşan bir vücut. Her adımda yeni duruş verilir;
/// kemik hızları önceki duruştan hesaplanır.
class Body {
  List<Bone> bones = const [];

  void setPose(List<Bone> next, double dt) {
    if (bones.length == next.length && dt > 0) {
      bones = [
        for (var i = 0; i < next.length; i++)
          next[i].withVelocity(
            (next[i].a - bones[i].a) * (1 / dt),
            (next[i].b - bones[i].b) * (1 / dt),
          ),
      ];
    } else {
      bones = next;
    }
  }

  /// Topa en derin değen kemik (yoksa null).
  Contact? touch(Vec3 p, double radius) {
    Contact? best;
    for (final b in bones) {
      final c = sphereVsBone(p, radius, b);
      if (c != null && (best == null || c.depth > best.depth)) best = c;
    }
    return best;
  }
}

/// İnsan duruşu. Vücut topa (−z yönüne) bakar.
/// Vücut orantısı: insan dışı kaleciler (ör. ayı) için üst gövde boyu, omuz genişliği,
/// kol boyu, kalınlık ve baş büyüklüğü. Bacaklar [buildHuman]'ın boyuyla gelir.
class BodyShape {
  /// Kalçanın üstündeki her şeyin dikey boyu (1: insan).
  final double upper;

  /// Omuz ve üst gövde genişliği.
  final double width;

  /// Kol boyu.
  final double arm;

  /// Gövde, kol ve bacak kalınlığı.
  final double girth;

  /// Baş büyüklüğü.
  final double head;

  /// Yüzün önündeki burun (m; 0: yok). Ayının uzun burnu: çarpışır.
  final double snout;

  /// Kalça genişliği (bacaklar arası).
  final double hips;

  const BodyShape({
    this.upper = 1,
    this.width = 1,
    this.arm = 1,
    this.girth = 1,
    this.head = 1,
    this.snout = 0,
    this.hips = 1,
  });

  static const human = BodyShape();

  /// Arka ayakları üstünde duran ayı (~2,3 m): kısa bacak, uzun gövde, uzun ön ayaklar,
  /// iri baş ve burun. Ölçüler hazır modelden (assets/models/animals/bear.glb).
  static const bear =
      BodyShape(upper: 1.85, width: 1.25, arm: 1.45, girth: 1.6, head: 1.6, snout: 0.3, hips: 1.8);

  /// Kertenkele adam (~2,35 m, miğferiyle): uzun gövde ve boyun, geniş zırhlı omuzlar.
  /// Ölçüler hazır modelden (assets/models/animals/lizardman.glb).
  static const lizard =
      BodyShape(upper: 1.68, width: 1.6, arm: 1.25, girth: 1.25, head: 1.4, hips: 1.4);

  /// Trol (~2,8 m): uzun bacaklar, iri gövde, geniş omuzlar. [buildHuman] boyu 2,69 ile.
  /// Ölçüler hazır modelden (assets/models/animals/troll.glb).
  static const troll =
      BodyShape(upper: 1.25, width: 1.77, arm: 1.05, girth: 1.5, head: 1.2, hips: 1.15);

  /// Kalçadan ele uzanma (m, boy ölçeği hariç): dalışta gövde bu kadar geride kalır.
  double get reach => 0.47 * upper + 0.62 * arm + 0.11;
}

class HumanPose {
  /// Leğen kemiğinin dünya konumu.
  final Vec3 pelvis;

  /// Vücudun yana yatışı (radyan): + değer başı +x yönüne yatırır.
  final double roll;

  /// Diz bükme (0 dik … 1 çömelmiş).
  final double crouch;

  /// Ellerin gitmek istediği dünya noktaları (kollar oraya uzanır).
  /// Null ise [arms] duruşu kullanılır.
  final Vec3? handL, handR;
  final ArmStyle arms;

  /// Başın yana dönüşü (m, görsel).
  final double headTurn;

  /// Dikey eksende dönüş (radyan). 0: yüz −z (topa/kameraya) bakar; π: kaleye bakar.
  final double yaw;

  /// Üst gövdenin öne eğilmesi (radyan, + öne).
  final double lean;

  /// Bacakların kalçadan öne (+) / arkaya (−) salınımı (radyan).
  final double legL, legR;

  /// Dizlerin ek bükülmesi (radyan; incik arkaya katlanır).
  final double kneeL, kneeR;

  /// Yüz ifadesi: ağız (−1 somurtkan, 0 kapalı, 1 açık / bağırıyor) ve göz açıklığı (0..1.4).
  final double mouth, eyes;

  /// Kollar için ince ayar: elleri biraz yukarı/aşağı ve dirsekleri dışarı açar.
  final double handLift, elbowOut;

  const HumanPose({
    required this.pelvis,
    this.roll = 0,
    this.crouch = 0,
    this.handL,
    this.handR,
    this.arms = ArmStyle.guard,
    this.headTurn = 0,
    this.yaw = 0,
    this.lean = 0,
    this.legL = 0,
    this.legR = 0,
    this.kneeL = 0,
    this.kneeR = 0,
    this.mouth = 0,
    this.eyes = 1,
    this.handLift = 0,
    this.elbowOut = 0,
  });
}

enum ArmStyle {
  /// Eller önde, kasıkta (baraj).
  guard,

  /// Kaleci bekleyişi: kollar yanlarda, eller önde açık.
  ready,

  /// Kollar havada.
  up,

  /// Eller başta.
  head,

  /// Eller belde (hayal kırıklığı).
  hips,

  /// Tek kol havada, yumruk (sevinç).
  fist,

  /// Eller dizlerde, öne eğik (yorgun / üzgün).
  knees,
}

/// Bir insanın kemiklerini kurar. [height] boy (m), [keeper] eldivenli kaleci.
List<Bone> buildHuman(HumanPose p, {double height = 1.85, bool keeper = false, BodyShape shape = BodyShape.human}) {
  final k = height / 1.85;
  final c = math.cos(p.roll), s = math.sin(p.roll);
  final cy = math.cos(p.yaw), sy = math.sin(p.yaw);
  final cl = math.cos(p.lean), sl = math.sin(p.lean);
  // Yerel (x yan, y yukarı, z ileri = yüzün tersi) → dünya:
  // önce eğilme (yalnız üst gövde), sonra yana yatış, sonra dönüş.
  Vec3 local(double x, double y, double z, {bool upper = false}) {
    var ly = y, lz = z;
    if (upper) {
      ly = y * cl + z * sl;
      lz = -y * sl + z * cl;
    }
    final rx = x * c + ly * s, ry = -x * s + ly * c;
    return Vec3(rx * cy - lz * sy, ry, rx * sy + lz * cy);
  }

  // Kalçanın üstü [shape] ile uzar ve genişler.
  Vec3 w(double x, double y, [double z = 0]) {
    final up = y > 0.1;
    return p.pelvis + local(up ? x * shape.width : x, up ? y * shape.upper : y, z, upper: up) * k;
  }

  // Bacaklar: uyluk kalçadan [leg] açısıyla öne/arkaya, incik dizden geriye katlanır.
  final bend = p.crouch;
  Vec3 swing(double angle, double len) => Vec3(0, -len * math.cos(angle), -len * math.sin(angle));
  (Vec3, Vec3, Vec3) leg(double side, double legA, double kneeA) {
    final thigh = legA + bend * 0.3;
    final shin = thigh - kneeA - bend * 0.6;
    final hip = Vec3(side * 0.1 * shape.hips, -0.02, 0);
    final knee = hip + swing(thigh, 0.46) + Vec3(side * 0.03, 0, 0);
    final foot = knee + swing(shin, 0.44) + Vec3(side * 0.02, 0, 0);
    final toe = foot + Vec3(0, -0.01, -0.17);
    Vec3 toW(Vec3 v) => p.pelvis + local(v.x, v.y, v.z) * k;
    return (toW(knee), toW(foot), toW(toe));
  }

  final neck = w(0, 0.5), headC = w(p.headTurn, 0.69), headTop = w(p.headTurn, 0.75);
  final shL = w(-0.21, 0.47), shR = w(0.21, 0.47);
  final hipL = w(-0.1 * shape.hips, -0.02), hipR = w(0.1 * shape.hips, -0.02);
  final (kneeL, footL, toeL) = leg(-1, p.legL, p.kneeL);
  final (kneeR, footR, toeR) = leg(1, p.legR, p.kneeR);

  (Vec3, Vec3) arm(Vec3 sh, Vec3? target, double side) {
    if (target != null) {
      final armLen = 0.62 * k * shape.arm;
      final d = target - sh;
      final l = d.length;
      final hand = l <= armLen || l < 1e-9 ? target : sh + d * (armLen / l);
      // Dirsek hafifçe dışa bükük.
      final out = (local(side, 0, 0)) * (0.05 * k);
      return ((sh + hand) * 0.5 + out, hand);
    }
    final hl = p.handLift, eo = p.elbowOut;
    return switch (p.arms) {
      ArmStyle.guard => (w(side * (0.24 + eo), 0.17, -0.05), w(side * 0.05, -0.03 + hl, -0.14)),
      ArmStyle.hips => (w(side * 0.36, 0.22, 0.02), w(side * 0.17, 0.02, -0.02)),
      ArmStyle.fist => side > 0
          ? (w(side * 0.32, 0.78, -0.04), w(side * 0.3, 1.06, -0.06))
          : (w(side * 0.3, 0.2, -0.1), w(side * 0.22, 0.38, -0.25)),
      ArmStyle.knees => (w(side * 0.25, 0.15, -0.2), w(side * 0.15, -0.38, -0.3)),
      ArmStyle.ready => (w(side * 0.36, 0.22, -0.1), w(side * 0.42, 0.25, -0.32)),
      ArmStyle.up => (w(side * 0.3, 0.77, -0.02), w(side * 0.38, 1.05, -0.04)),
      ArmStyle.head => (w(side * 0.36, 0.72, -0.08), w(side * 0.1, 0.86, -0.06)),
    };
  }

  final (elL, haL) = arm(shL, p.handL, -1);
  final (elR, haR) = arm(shR, p.handR, 1);
  final handR0 = keeper ? 0.085 : 0.048;

  final ht = p.headTurn;
  final g = shape.girth, gh = shape.head, ga = 1 + (shape.girth - 1) * 0.8;
  final bones = <Bone>[
    // Gövde: belde ince, göğüste geniş, önden arkaya yassı.
    Bone(w(0, 0.05), w(0, 0.36), 0.125 * k * g, Part.torso, rb: 0.165 * k * g, flat: 0.62),
    Bone(neck, w(0, 0.6), 0.056 * k * g, Part.neck, rb: 0.05 * k * g),
    // Baş: hafif yumurta biçimli.
    Bone(headC, headTop, 0.108 * k * gh, Part.head, flat: 0.95),
    Bone(shL, elL, 0.062 * k * ga, Part.upperArm, rb: 0.05 * k * ga),
    Bone(elL, haL, 0.05 * k * ga, Part.forearm, rb: 0.038 * k * ga),
    Bone(haL, haL, handR0 * k * ga, Part.hand),
    Bone(shR, elR, 0.062 * k * ga, Part.upperArm, rb: 0.05 * k * ga),
    Bone(elR, haR, 0.05 * k * ga, Part.forearm, rb: 0.038 * k * ga),
    Bone(haR, haR, handR0 * k * ga, Part.hand),
    Bone(hipL, kneeL, 0.096 * k * g, Part.thigh, rb: 0.064 * k * g, flat: 0.92),
    Bone(kneeL, footL, 0.064 * k * g, Part.shin, rb: 0.04 * k * g),
    Bone(footL, toeL, 0.055 * k, Part.foot, rb: 0.045 * k),
    Bone(hipR, kneeR, 0.096 * k * g, Part.thigh, rb: 0.064 * k * g, flat: 0.92),
    Bone(kneeR, footR, 0.064 * k * g, Part.shin, rb: 0.04 * k * g),
    Bone(footR, toeR, 0.055 * k, Part.foot, rb: 0.045 * k),
    // Omuz genişliği ve kalça (şort).
    Bone(w(-0.12, 0.36), w(0.12, 0.36), 0.095 * k * g, Part.torso, flat: 0.68),
    Bone(w(-0.085 * shape.hips, 0.03), w(0.085 * shape.hips, 0.03), 0.112 * k * g, Part.thigh, flat: 0.78),
    // Burun (ayı): başın önünde, çarpışır.
    if (shape.snout > 0)
      Bone(w(ht, 0.68), w(ht, 0.66, -shape.snout / k), 0.07 * k * gh, Part.head, rb: 0.05 * k * gh),
    // Burun ve kulaklar (yalnızca görünüş).
    Bone(w(ht, 0.705, -0.1), w(ht, 0.69, -0.112), 0.02 * k, Part.neck, rb: 0.016 * k, cosmetic: true),
    Bone(w(ht - 0.104, 0.71), w(ht - 0.104, 0.71), 0.027 * k, Part.neck, cosmetic: true),
    Bone(w(ht + 0.104, 0.71), w(ht + 0.104, 0.71), 0.027 * k, Part.neck, cosmetic: true),
    // Saç hacmi (başın üstünden ve arkasından taşar), gözler, göz bebekleri, kaşlar.
    Bone(w(ht, 0.748, 0.022), w(ht, 0.748, 0.022), 0.104 * k, Part.hair, cosmetic: true),
    for (final e in const [-1.0, 1.0]) ...[
      Bone(w(ht + e * 0.042, 0.716, -0.128), w(ht + e * 0.042, 0.716, -0.128), 0.024 * k * p.eyes, Part.eye,
          cosmetic: true),
      Bone(w(ht + e * 0.04, 0.713, -0.146), w(ht + e * 0.04, 0.713, -0.146), 0.012 * k, Part.pupil,
          cosmetic: true),
      Bone(w(ht + e * 0.07, 0.748, -0.13), w(ht + e * 0.02, 0.752, -0.136), 0.008 * k, Part.brow,
          cosmetic: true),
    ],
    // Ağız: ifadeye göre kapalı çizgi, açık "O" ya da aşağı kıvrık.
    ...mouthBones(w, ht, k, p.mouth),
  ];
  return liftAboveGround(bones);
}

/// Hiçbir kemik yerin altına girmesin.
List<Bone> liftAboveGround(List<Bone> bones) {
  var low = double.infinity;
  for (final b in bones) {
    low = math.min(low, math.min(b.a.y - b.r, b.b.y - b.rb));
  }
  if (low >= 0) return bones;
  final up = Vec3(0, -low, 0);
  return [for (final b in bones) b.shifted(up)];
}

/// Boss troll zürafa. Barajda yan durur (gövdesi x boyunca), başını topa çevirir.
/// [dir] boynun hangi yanda olduğu (+1 sağ, −1 sol), [sway] boyun salınımı (m),
/// [droop] gol yiyince boynun düşmesi (0..1), [hop] sevinç zıplaması (m).
List<Bone> buildGiraffe(Vec3 feet,
    {double sway = 0, double droop = 0, double hop = 0, double dir = 1}) {
  final x = feet.x, z = feet.z, y0 = hop;
  Vec3 at(double dx, double y, [double dz = 0]) => Vec3(x + dx * dir, y0 + y, z + dz);

  final chest = at(0.34, 1.74), rump = at(-0.44, 1.62);
  // Boyun kökü ve boyu hazır modelden (boyun ~1,25 m): görünen baş ile çarpışan baş aynı yerde.
  final neckBase = at(0.37, 2.08);
  final headUp = 3.25 - droop * 0.6;
  final head = Vec3(x + (0.6 + sway) * dir, y0 + headUp, z - 0.1 - droop * 0.25);
  // Çizgi film oranı: baş gerçeğinden 1,4 kat büyük (troll ifadesi okunsun).
  const hs = 1.4;
  Vec3 hd(double dx, double dy, double dz) => head + Vec3(dx, dy, dz) * hs;
  final snoutTip = hd(0.02 * dir, -0.12 - droop * 0.05, -0.26);
  final bones = <Bone>[
    // Bacaklar: uyluk + incik, koyu toynak. Ölçüler hazır zürafa modelinin duruşundan
    // (assets/models/animals/giraffe.glb, 3 m baş yüksekliğine ölçekli): ön bacaklar öne,
    // arka bacaklar arkaya hafif açık; görünen bacakla çarpışan bacak aynı yerde.
    for (final (top, knee, hoof, dz) in const [
      (0.40, 0.57, 0.66, -0.2), (0.40, 0.57, 0.66, 0.2), // ön
      (-0.42, -0.55, -0.66, -0.2), (-0.42, -0.55, -0.66, 0.2), // arka
    ]) ...[
      Bone(at(top, 1.56, dz), at(knee, 0.75, dz), 0.075, Part.hide, rb: 0.058),
      Bone(at(knee, 0.75, dz), at(hoof, 0.09, dz), 0.058, Part.hide, rb: 0.045),
      Bone(at(hoof, 0.07, dz - 0.02), at(hoof, 0.05, dz - 0.07), 0.055, Part.hoof),
    ],
    // Gövde: göğüs önde ve yukarıda, sağrı arkada.
    Bone(rump, chest, 0.27, Part.torso, rb: 0.31, flat: 0.95),
    // Takım renginde kuşak (gövdenin ortasında, biraz dışarı taşar).
    Bone(rump.lerp(chest, 0.4), rump.lerp(chest, 0.66), 0.302, Part.band, rb: 0.305, flat: 0.95,
        cosmetic: true),
    // Boyun: dipte kalın, başa doğru incelir.
    Bone(neckBase, head - const Vec3(0, 0.1, 0), 0.15, Part.hide, rb: 0.085),
    // Kafatası ve uzun burun.
    Bone(hd(-0.03 * dir, 0.02, 0.06), hd(0.01 * dir, -0.02, -0.08), 0.182, Part.hide),
    Bone(hd(0.01 * dir, -0.04, -0.1), snoutTip, 0.133, Part.snout, rb: 0.112),
    // Kuyruk ve püskülü.
    Bone(at(-0.68, 1.66), at(-0.8, 1.15), 0.025, Part.hide),
    Bone(at(-0.8, 1.15), at(-0.82, 1.02), 0.05, Part.mane, cosmetic: true),
    // Yele: boynun arkasında koyu şerit.
    Bone(neckBase + const Vec3(0, 0.05, 0.12), hd(-0.05 * dir, -0.05, 0.1), 0.063, Part.mane,
        rb: 0.042, cosmetic: true),
    // Boynuzcuklar (topuzlu).
    for (final s in const [-1.0, 1.0]) ...[
      Bone(hd(s * 0.06, 0.1, 0.03), hd(s * 0.08, 0.27, 0.05), 0.036, Part.hide),
      Bone(hd(s * 0.08, 0.28, 0.05), hd(s * 0.08, 0.28, 0.05), 0.059, Part.mane,
          cosmetic: true),
      // Kulaklar: yana açık.
      Bone(hd(s * 0.12, 0.06, 0.05), hd(s * 0.25, 0.1, 0.07), 0.056, Part.hide,
          rb: 0.035, cosmetic: true),
      // Kocaman troll gözleri ve göz bebekleri (topa bakar: aşağı ve öne).
      Bone(hd(s * 0.075, 0.03, -0.1), hd(s * 0.075, 0.03, -0.1), 0.077, Part.eye,
          cosmetic: true),
      Bone(hd(s * 0.07, 0.01, -0.152), hd(s * 0.07, 0.01, -0.152), 0.034, Part.pupil,
          cosmetic: true),
    ],
    // Alaycı kaş: biri kalkık.
    Bone(hd(-0.12, 0.1, -0.12), hd(-0.03, 0.12, -0.13), 0.022, Part.brow,
        cosmetic: true),
    Bone(hd(0.03, 0.15, -0.12), hd(0.12, 0.2, -0.11), 0.022, Part.brow,
        cosmetic: true),
    // Dışarı sarkan dil (gol yiyince içeri).
    if (droop < 0.5)
      Bone(snoutTip + Vec3(0.02 * dir, -0.05, -0.02), snoutTip + Vec3(0.06 * dir, -0.17, -0.04), 0.03,
          Part.tongue, rb: 0.035, cosmetic: true),
  ];
  return bones;
}

/// Ağız kemikleri (yalnızca görünüş). [m]: −1 somurtkan, 0 kapalı, 1 açık.
List<Bone> mouthBones(Vec3 Function(double, double, [double]) w, double ht, double k, double m) {
  if (m > 0.3) {
    // Açık ağız: bağırış / şaşkınlık (yuvarlak, koyu).
    final r = (0.014 + 0.01 * m) * k;
    return [Bone(w(ht, 0.655, -0.1), w(ht, 0.65, -0.1), r, Part.mouth, cosmetic: true)];
  }
  if (m < -0.3) {
    // Somurtkan: köşeleri aşağı inen iki kısa çizgi.
    return [
      Bone(w(ht - 0.028, 0.648, -0.098), w(ht, 0.658, -0.104), 0.0055 * k, Part.mouth, cosmetic: true),
      Bone(w(ht, 0.658, -0.104), w(ht + 0.028, 0.648, -0.098), 0.0055 * k, Part.mouth, cosmetic: true),
    ];
  }
  return [Bone(w(ht - 0.022, 0.656, -0.102), w(ht + 0.022, 0.656, -0.102), 0.005 * k, Part.mouth, cosmetic: true)];
}

/// Bir insan iskeletinin yüzünün baktığı yön (karakterin kendi ekseni).
/// Gövde yukarısı × kalça yanı: iskelette yerel −z, yani yüz tarafı.
Vec3 faceOf(List<Bone> bones) =>
    (bones[0].b - bones[0].a).normalized.cross((bones[16].b - bones[16].a).normalized).normalized;
