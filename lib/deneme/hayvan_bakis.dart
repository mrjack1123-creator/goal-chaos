// DENEME: Boss modellerini (zürafa, ayı, trol, timsah, kertenkele adam) oyuncunun yanında,
// istenen boyla görmek için. Oyunun parçası değil.
//   flutter build web --release -t lib/deneme/hayvan_bakis.dart -o build/web_hayvan
// Adres: ?aci=0.6 (dönüş), ?z=-11 ?y=2.6 ?x=0 (kamera).


import 'package:flutter/material.dart' hide Animation;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: HayvanBakis()));

class HayvanBakis extends StatefulWidget {
  const HayvanBakis({super.key});
  @override
  State<HayvanBakis> createState() => _HayvanBakisState();
}

class _HayvanBakisState extends State<HayvanBakis> {
  final Scene scene = Scene();
  bool ready = false;
  final List<String> info = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Modelin dünya kutusu: her ağ parçasının yerel kutusu, düğümün dünya dönüşümüyle.
  vm.Aabb3 _bounds(Node root) {
    final box = vm.Aabb3.minMax(vm.Vector3.all(1e9), vm.Vector3.all(-1e9));
    void walk(Node n) {
      for (final p in n.mesh?.primitives ?? const <MeshPrimitive>[]) {
        final b = p.geometry.localBounds;
        if (b == null) continue;
        final m = n.globalTransform;
        for (var i = 0; i < 8; i++) {
          final c = vm.Vector3(
            i & 1 == 0 ? b.min.x : b.max.x,
            i & 2 == 0 ? b.min.y : b.max.y,
            i & 4 == 0 ? b.min.z : b.max.z,
          );
          box.hullPoint(m.transformed3(c));
        }
      }
      n.children.forEach(walk);
    }

    walk(root);
    return box;
  }

  Future<void> _place(String asset, String name, double height, double x, double aci) async {
    final model = await loadScene(asset);
    final holder = Node()..add(model);
    scene.add(holder);
    // Gölge diski gibi süs parçalarını gizle.
    void hide(Node n) {
      if (n.name.startsWith('Circle')) n.visible = false;
      n.children.forEach(hide);
    }

    hide(model);
    var b = _bounds(holder);
    if (b.max.y < b.min.y) b = vm.Aabb3.minMax(vm.Vector3.zero(), vm.Vector3(0, 1, 0)); // kutu yok
    final h = b.max.y - b.min.y;
    // İskeletli modellerde düğüm kutusu yanıltabiliyor: ?<ad>=çarpan ile elle düzeltilir.
    final fix = double.tryParse(Uri.base.queryParameters[name] ?? '') ?? 1.0;
    final s = (h > 0 ? height / h : 1.0) * fix;
    final cx = (b.min.x + b.max.x) / 2, cz = (b.min.z + b.max.z) / 2;
    // Önce ölçekle, sonra tabanı yere, ortayı x'e koy.
    holder
      ..scale = vm.Vector3.all(s)
      ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), aci)
      ..position = vm.Vector3(x - cx * s, -b.min.y * s, -cz * s);
    info.add('$name: kutu ${(b.max.x - b.min.x).toStringAsFixed(2)} × ${h.toStringAsFixed(2)} × '
        '${(b.max.z - b.min.z).toStringAsFixed(2)} → ölçek ${s.toStringAsFixed(4)}');
  }

  Future<void> _load() async {
    await Scene.initializeStaticResources();
    scene.add(Node(
      mesh: Mesh(PlaneGeometry(width: 60, depth: 60),
          PhysicallyBasedMaterial()..baseColorFactor = vm.Vector4(0.24, 0.6, 0.22, 1)),
    ));
    final q = Uri.base.queryParameters;
    final aci = double.tryParse(q['aci'] ?? '') ?? 0.6;
    // Hedef boylar (m): ayı dört ayakta 1.5 (sırt), trol 2.8, timsah 2.5, kertenkele adam 2.1, zürafa 4.6.
    const list = [
      ('assets/models/animals/bear.glb', 'ayı', 1.5),
      ('assets/models/animals/troll.glb', 'trol', 2.8),
      ('assets/models/player_male.glb', 'oyuncu', 1.82),
      ('assets/models/animals/alligator.glb', 'timsah', 2.5),
      ('assets/models/animals/lizardman.glb', 'kertenkele', 2.1),
      ('assets/models/animals/giraffe.glb', 'zürafa', 4.6),
    ];
    for (var i = 0; i < list.length; i++) {
      final (a, n, h) = list[i];
      try {
        await _place(a, n, h, -6.0 + i * 2.4, aci);
      } catch (e) {
        info.add('$n: YÜKLENEMEDİ $e');
      }
    }
    if (mounted) setState(() => ready = true);
  }

  @override
  Widget build(BuildContext context) {
    final q = Uri.base.queryParameters;
    final z = double.tryParse(q['z'] ?? '') ?? -13.0;
    final y = double.tryParse(q['y'] ?? '') ?? 2.6;
    final x = double.tryParse(q['x'] ?? '') ?? 0;
    return Scaffold(
      body: Stack(children: [
        if (ready)
          SceneView(scene,
              camera: PerspectiveCamera(position: vm.Vector3(x, y, z), target: vm.Vector3(x, 1.6, 0))),
        Positioned(
          left: 8,
          top: 8,
          child: Text(info.join('\n'), style: const TextStyle(fontSize: 11)),
        ),
        if (!ready) const Center(child: Text('yükleniyor…')),
      ]),
    );
  }
}

