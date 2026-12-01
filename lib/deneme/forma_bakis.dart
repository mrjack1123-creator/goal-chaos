// DENEME: Formayı yakından incelemek için (oyunun parçası değil).
//   flutter build web --release -t lib/deneme/forma_bakis.dart -o build/web_forma
// Üç oyuncu: önden, yandan, arkadan. Kollar oyundaki gibi aşağıda.

import 'dart:math' as math;

import 'package:flutter/material.dart' hide Animation;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../game/kit_texture.dart';
import '../game/kits.dart';

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: FormaBakis()));

class FormaBakis extends StatefulWidget {
  const FormaBakis({super.key});
  @override
  State<FormaBakis> createState() => _FormaBakisState();
}

class _FormaBakisState extends State<FormaBakis> {
  final Scene scene = Scene();
  bool ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await Scene.initializeStaticResources();
    scene.add(Node(
      mesh: Mesh(PlaneGeometry(width: 30, depth: 30),
          PhysicallyBasedMaterial()..baseColorFactor = vm.Vector4(0.24, 0.6, 0.22, 1)),
    ));
    final base = await loadScene('assets/models/player_male.glb');
    final kits = [Kit.samples[0], Kit.home, Kit.samples[1]];
    for (var i = 0; i < 3; i++) {
      final kit = kits[i];
      final p = base.clone();
      final holder = Node()
        ..add(p)
        ..position = vm.Vector3(-0.9 + i * 0.9, 0, 0)
        ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), [0.0, math.pi / 2, math.pi][i]);
      scene.add(holder);
      final (px, size) = await KitTexture.build(kit, const Color(0xFF15161A));
      final (spx, ss) = KitTexture.shirtPanel(kit, number: const [4, 10, 7][i]);
      final shirtTex = Texture2D.fromPixels(spx, ss, ss);
      final tex = Texture2D.fromPixels(px, size, size);
      for (final name in const ['SuperHero_Male', 'KitShirt']) {
        for (final prim in p.getChildByName(name)?.mesh?.primitives ?? const <MeshPrimitive>[]) {
          prim.material = PhysicallyBasedMaterial(baseColorTexture: name == 'KitShirt' ? shirtTex : tex)
            ..roughnessFactor = 0.8
            ..metallicFactor = 0;
        }
      }
      for (final prim in p.getChildByName('Eyebrows')?.mesh?.primitives ?? const <MeshPrimitive>[]) {
        final m = prim.material;
        prim.material = PhysicallyBasedMaterial(baseColorTexture: m is PhysicallyBasedMaterial ? m.baseColorTexture : null)
          ..baseColorFactor = vm.Vector4(0.06 * 1.6, 0.045 * 1.6, 0.03 * 1.6, 1)
          ..metallicFactor = 0;
      }
      final (cpx, cw, ch) = KitTexture.cloth(kit, const Color(0xFF15161A));
      final ctex = Texture2D.fromPixels(cpx, cw, ch);
      for (final prim in p.getChildByName('Kit')?.mesh?.primitives ?? const <MeshPrimitive>[]) {
        prim.material = PhysicallyBasedMaterial(baseColorTexture: ctex)
          ..roughnessFactor = 0.9
          ..metallicFactor = 0;
      }
      // Duruş: ?kol=1.2 kolları indirir (oyundaki gibi), ?kol=-1.3 havaya kaldırır (kaleci uzanışı);
      // ?bacak=1.2 sağ bacağı öne kaldırır (şut).
      final q = Uri.base.queryParameters;
      final kol = double.tryParse(q['kol'] ?? '') ?? 1.2;
      final bacak = double.tryParse(q['bacak'] ?? '') ?? 0;
      final modelRot = p.globalTransform.getRotation();
      final modelInv = vm.Matrix4.inverted(p.globalTransform);
      void turn(String name, vm.Vector3 modelAxis, double angle) {
        final n = p.getChildByName(name);
        if (n == null || angle == 0) return;
        final pr = n.parent!.globalTransform.getRotation()..invert();
        final axis = (pr * (modelRot * modelAxis))..normalize();
        n.rotation = vm.Quaternion.axisAngle(axis, angle) * n.rotation;
      }

      for (final side in ['l', 'r']) {
        final n = p.getChildByName('upperarm_$side');
        if (n == null) continue;
        final x = modelInv.transformed3(n.globalTransform.getTranslation()).x;
        turn('upperarm_$side', vm.Vector3(0, 0, 1), (x > 0 ? -1 : 1) * kol);
      }
      turn('thigh_r', vm.Vector3(1, 0, 0), -bacak);
    }
    if (mounted) setState(() => ready = true);
  }

  @override
  Widget build(BuildContext context) {
    final q = Uri.base.queryParameters;
    final z = double.tryParse(q['z'] ?? '') ?? -3.2, x = double.tryParse(q['x'] ?? '') ?? 0;
    final y = double.tryParse(q['y'] ?? '') ?? 1.2;
    return Scaffold(
      body: ready
          ? SceneView(scene, camera: PerspectiveCamera(position: vm.Vector3(x, y, z), target: vm.Vector3(x, 1.05, 0)))
          : const Center(child: Text('yükleniyor…')),
    );
  }
}
