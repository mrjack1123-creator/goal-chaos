// DENEME: Ayı kaleciyi yakından görmek için (oyunun parçası değil).
//   flutter build web --release -t lib/deneme/ayi_bakis.dart -o build/web_ayi
// Adres: ?hayvan=ayi|trol|timsah ; ?poz=bekle | dalis | sevinc | yuksek ;  ?fizik=1 çarpışma kemiklerini çizer;
//        ?aci=0 (önden) … 3.14 (arkadan); ?uzak=4.5 kamera uzaklığı.

import 'dart:math' as math;

import 'package:flutter/material.dart' hide Animation;

import '../game/scene_people.dart';
import '../physics/body.dart';
import '../physics/camera.dart';
import '../physics/keeper.dart';
import '../physics/vec3.dart';

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: AyiBakis()));

class AyiBakis extends StatefulWidget {
  const AyiBakis({super.key});
  @override
  State<AyiBakis> createState() => _AyiBakisState();
}

class _AyiBakisState extends State<AyiBakis> {
  ScenePeople? people;
  String err = '';

  @override
  void initState() {
    super.initState();
    ScenePeople.load().then((p) => setState(() => people = p), onError: (e) => setState(() => err = '$e'));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF3A8A3A),
        body: people == null
            ? Center(child: Text(err.isEmpty ? 'yükleniyor…' : err))
            : CustomPaint(painter: _Painter(people!), size: Size.infinite),
      );
}

class _Painter extends CustomPainter {
  final ScenePeople people;
  _Painter(this.people);

  @override
  void paint(Canvas canvas, Size size) {
    final q = Uri.base.queryParameters;
    final poz = q['poz'] ?? 'bekle';
    final pelvis = Vec3(0, 0.88, 0);
    final pose = switch (poz) {
      'dalis' => HumanPose(
          pelvis: const Vec3(0.9, 1.0, 0),
          roll: 1.0,
          handL: const Vec3(2.2, 2.0, -0.2),
          handR: const Vec3(2.25, 1.8, -0.2),
          mouth: 0.7),
      'sevinc' => HumanPose(pelvis: pelvis, arms: ArmStyle.up, mouth: 1),
      'yuksek' => HumanPose(
          pelvis: const Vec3(0, 1.1, 0), handL: const Vec3(-0.2, 3.0, -0.3), handR: const Vec3(0.2, 3.0, -0.3)),
      _ => HumanPose(pelvis: pelvis, crouch: 0.35, arms: ArmStyle.ready),
    };
    // ?hayvan=timsah: yerde yatan timsah (?lift=0..1 baş kalkışı, ?agiz=0..1).
    final timsah = q['hayvan'] == 'timsah', trol = q['hayvan'] == 'trol';
    final lift = double.tryParse(q['lift'] ?? '') ?? 0.3, agiz = double.tryParse(q['agiz'] ?? '') ?? 0.6;
    const crocPelvis = Vec3(-0.5, CrocKeeper.crocPelvisY, 0);
    // ?poz=uzgun: gol yemiş boss (kalecinin kendi tepkisi; birkaç adım ilerletilir).
    List<Bone>? sadBones;
    if (poz == 'uzgun' && !timsah) {
      final k = Keeper(
          skill: const KeeperSkill(), homeX: 0, z: 0,
          shape: trol ? BodyShape.troll : BodyShape.bear, height: trol ? 2.69 : 1.88)
        ..sad = true;
      for (var i = 0; i < 40; i++) {
        k.settle(i / 60, 1 / 60);
      }
      sadBones = k.body.bones;
    }
    final bones = sadBones ?? (timsah
        ? buildCrocodile(crocPelvis, 1, lift, agiz)
        : (trol
            ? buildHuman(pose, height: 2.69, keeper: true, shape: BodyShape.troll)
            : buildHuman(pose, height: 1.88, keeper: true, shape: BodyShape.bear)));
    final aci = double.tryParse(q['aci'] ?? '') ?? 0.4;
    final uzak = double.tryParse(q['uzak'] ?? '') ?? 5.5;
    // Kamera ayının önünde (−z tarafı), [aci] kadar çevrilmiş, 1.3 m yükseklikte.
    final cx = 0.4 + uzak * math.sin(aci), cz = -uzak * math.cos(aci);
    final cam = Camera.look(Vec3(cx, 1.3, cz), math.atan2(0.4 - cx, -cz), size.width, size.height,
        focalScale: 0.9);
    // Kale direklerini görüş dışına al (bu sayfada kale yok).
    people.posts([for (var i = 0; i < 3; i++) Bone(const Vec3(0, -50, 0), const Vec3(0, -49, 0), 0.01, Part.torso)]);
    if (timsah) {
      people.croc(crocPelvis, 1, lift, agiz, 0);
    } else if (trol) {
      people.troll(bones);
    } else {
      people.bear(bones);
    }
    people.render(canvas, cam);
    if (q['fizik'] == '1') {
      final paint = Paint()
        ..color = const Color(0x88FF00FF)
        ..strokeCap = StrokeCap.round;
      for (final b in bones) {
        if (b.cosmetic) continue;
        final pa = cam.project(b.a), pb = cam.project(b.b);
        final px = (cam.project(b.a + Vec3(b.r, 0, 0)).dx - pa.dx).abs();
        canvas.drawLine(pa, pb, paint..strokeWidth = math.max(1.5, px * 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Painter old) => true;
}
