// DENEME: Hazır (CC0, Quaternius) insan modelini flutter_scene ile çizmek.
// Oyunun parçası değil; ayrı giriş noktası:
//   flutter build web --release -t lib/deneme/scene_deneme.dart -o build/web_deneme
// Ölçülenler: yükleme, model görünüşü, forma boyama, iskelet (kemik) ile duruş.


import 'package:flutter/material.dart' hide Animation;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../game/kit_texture.dart';
import '../game/kits.dart';

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: SceneDeneme()));

class SceneDeneme extends StatefulWidget {
  const SceneDeneme({super.key});
  @override
  State<SceneDeneme> createState() => _SceneDenemeState();
}

/// Bir oyuncunun iskeleti: kemik düğümleri ve dinlenme dönüşleri.
class _Rig {
  final Map<String, Node> joints;
  final Map<String, vm.Quaternion> rest;
  _Rig(this.joints) : rest = {for (final e in joints.entries) e.key: e.value.rotation};

  /// Kemiği DÜNYA eksenine göre döndürür (dinlenme duruşundan itibaren).
  void rotateWorld(String name, vm.Vector3 axis, double angle) {
    final n = joints[name];
    final parent = n?.parent;
    if (n == null || parent == null) return;
    final pr = parent.globalTransform.getRotation()..invert();
    final local = (pr * axis)..normalize();
    n.rotation = vm.Quaternion.axisAngle(local, angle) * rest[name]!;
  }
}

class _SceneDenemeState extends State<SceneDeneme> {
  final Scene scene = Scene();
  bool ready = false;
  String info = 'yükleniyor…';
  final List<_Rig> _rigs = [];
  final List<Node> _players = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sw = Stopwatch()..start();
    await Scene.initializeStaticResources();
    scene.add(Node(
      mesh: Mesh(PlaneGeometry(width: 30, depth: 30),
          PhysicallyBasedMaterial()..baseColorFactor = vm.Vector4(0.24, 0.6, 0.22, 1)),
    ));
    final base = await loadScene('assets/models/player_male.glb');
    final hairs = [
      for (final h in const ['Hair_SimpleParted', 'Hair_Buzzed', 'Hair_Long', 'Hair_Beard'])
        await loadScene('assets/models/hair/$h.glb'),
    ];
    // Animasyon kütüphanesi (CC0, Quaternius): kemik adları modelle aynı.
    // Animasyon paketi oyuna konmadı (7.6 MB); kaynağı inkick-kaynaklar'da. Yoksa animasyonsuz.
    Node animLib;
    try {
      animLib = await loadScene('assets/models/anim/UAL1_Standard.glb');
    } catch (_) {
      animLib = Node();
    }
    Animation? anim(String name) {
      Animation? find(Node n) {
        final a = n.findAnimationByName(name);
        if (a != null) return a;
        for (final c in n.children) {
          final r = find(c);
          if (r != null) return r;
        }
        return null;
      }

      return find(animLib);
    }

    final loadMs = sw.elapsedMilliseconds;

    // Takım dokuları: baraj kırmızı, yakın oyuncu bizim turkuaz forma.
    final kits = [
      (Kit.samples[0], 'assets/models/skin_male_dark.png', const Color(0xFF15161A)),
      (Kit.samples[0], 'assets/models/skin_male_light.png', const Color(0xFFF2F2F2)),
      (Kit.samples[0], 'assets/models/skin_male_dark.png', const Color(0xFFFF6A1A)),
      (Kit.samples[0], 'assets/models/skin_male_light.png', const Color(0xFF2F6BFF)),
      (Kit.home, 'assets/models/skin_male_dark.png', const Color(0xFF9CFF3A)),
    ];
    final texSw = Stopwatch()..start();
    final texCache = <String, Texture2D>{};
    for (var i = 0; i < 5; i++) {
      final holder = Node();
      final p = base.clone();
      holder.add(p);
      holder.position = i < 4 ? vm.Vector3(-1.2 + i * 0.75, 0, 6) : vm.Vector3(0.7, 0, 1.6);
      scene.add(holder);

      // Forma: gövde malzemesine takım dokusu.
      final (kit, skinAsset, boots) = kits[i];
      final key = '${kit.shirt.toARGB32()}-$skinAsset-${boots.toARGB32()}';
      final tex = texCache[key] ??= await () async {
        final (px, size) = await KitTexture.build(kit, boots, skinAsset: skinAsset);
        return Texture2D.fromPixels(px, size, size);
      }();
      final body = p.getChildByName('SuperHero_Male');
      final prim = body?.mesh?.primitives.first;
      if (prim != null) {
        prim.material = PhysicallyBasedMaterial(baseColorTexture: tex)
          ..roughnessFactor = 0.75
          ..metallicFactor = 0;
      }

      final joints = <String, Node>{};
      void walk(Node n) {
        if (n.name.isNotEmpty) joints[n.name] = n;
        for (final c in n.children) {
          walk(c);
        }
      }

      walk(p);
      _players.add(p);
      _rigs.add(_Rig(joints));

      // Saç: modelin dinlenme duruşundaki yerinde, kafa kemiğine bağlı (kafa dönünce o da döner).
      final head = joints['Head'];
      if (head != null) {
        final styles = [
          [0], [1], [2], [0, 3], [1, 3],
        ][i];
        for (final s in styles) {
          final hn = hairs[s].clone();
          // Saç dokusu gri gelir: her oyuncuya kendi saç rengi (siyah, kahve, sarı, kızıl, koyu kahve).
          final hc = const [
            [0.08, 0.06, 0.05], [0.32, 0.2, 0.12], [0.85, 0.66, 0.38], [0.55, 0.24, 0.1], [0.16, 0.1, 0.07],
          ][i];
          void tint(Node n) {
            for (final pr in n.mesh?.primitives ?? const <MeshPrimitive>[]) {
              final m = pr.material;
              if (m is PhysicallyBasedMaterial) {
                // Klonlar malzemeyi paylaşır: her oyuncuya kendi kopyası.
                pr.material = PhysicallyBasedMaterial(baseColorTexture: m.baseColorTexture)
                  ..baseColorFactor = vm.Vector4(hc[0] * 2.2, hc[1] * 2.2, hc[2] * 2.2, 1)
                  ..roughnessFactor = 0.8
                  ..metallicFactor = 0;
              }
            }
            n.children.forEach(tint);
          }

          tint(hn);
          hn.localTransform = vm.Matrix4.inverted(head.globalTransform) * p.globalTransform;
          head.add(hn);
        }
      }
    }
    // Animasyonlar: baraj bekler (her biri ayrı anda başlar), yakın oyuncu koşar.
    final idle = anim('Idle_Loop'), jog = anim('Jog_Fwd_Loop');
    for (var i = 0; i < _players.length; i++) {
      final a = i == 4 ? jog : idle;
      if (a == null) continue;
      final clip = _players[i].createAnimationClip(a)
        ..loop = true
        ..playbackTimeScale = i == 4 ? 1.0 : 0.9 + 0.05 * i;
      clip.gotoAndPlay(i * 0.6);
    }
    final names = [idle?.name, jog?.name];
    info = 'animasyonlar: $names · model ${loadMs} ms · 5 forma dokusu ${texSw.elapsedMilliseconds} ms';
    if (mounted) setState(() => ready = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        if (ready)
          SceneView(
            scene,
            camera: PerspectiveCamera(position: vm.Vector3(0.5, 1.9, -1.6), target: vm.Vector3(0, 1.1, 4)),
          ),
        Positioned(
          left: 8,
          top: 8,
          right: 8,
          child: Text(info, style: const TextStyle(color: Colors.white, fontSize: 12, backgroundColor: Colors.black54)),
        ),
      ]),
    );
  }
}
