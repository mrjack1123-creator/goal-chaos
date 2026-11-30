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
}

/// Kemik: iki uç noktası ve yarıçapı olan bir kapsül (a == b ise küre).
/// Hem fizik çarpışması hem de 3B çizim bu kapsülü kullanır;
/// bu yüzden ekranda gördüğün şey, topun çarptığı şeyin ta kendisidir.
class Bone {
  final Vec3 a, b;
  final double r;
  final Part part;

  /// Uç noktaların hızı (m/sn). Hareket eden kaleci eli topu iter.
  final Vec3 va, vb;

  const Bone(this.a, this.b, this.r, this.part,
      {this.va = Vec3.zero, this.vb = Vec3.zero});

  Bone withVelocity(Vec3 va, Vec3 vb) => Bone(a, b, r, part, va: va, vb: vb);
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
  final ab = bone.b - bone.a;
  final len2 = ab.lengthSquared;
  final t = len2 < 1e-12 ? 0.0 : ((p - bone.a).dot(ab) / len2).clamp(0.0, 1.0);
  final q = bone.a + ab * t;
  final d = p - q;
  final dist = d.length;
  final reach = radius + bone.r;
  if (dist >= reach) return null;
  final n = dist < 1e-9 ? const Vec3(0, 0, -1) : d * (1 / dist);
  return Contact(n, reach - dist, bone.va.lerp(bone.vb, t), bone);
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

  const HumanPose({
    required this.pelvis,
    this.roll = 0,
    this.crouch = 0,
    this.handL,
    this.handR,
    this.arms = ArmStyle.guard,
    this.headTurn = 0,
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
}

/// Bir insanın kemiklerini kurar. [height] boy (m), [keeper] eldivenli kaleci.
List<Bone> buildHuman(HumanPose p, {double height = 1.85, bool keeper = false}) {
  final k = height / 1.85;
  final c = math.cos(p.roll), s = math.sin(p.roll);
  // Yerel (x yan, y yukarı, z ileri=−kameraya doğru) → dünya.
  Vec3 w(double x, double y, [double z = 0]) =>
      Vec3(p.pelvis.x + (x * c + y * s) * k, p.pelvis.y + (-x * s + y * c) * k, p.pelvis.z + z * k);

  final bend = p.crouch;
  final neck = w(0, 0.5), headC = w(p.headTurn, 0.72);
  final shL = w(-0.21, 0.47), shR = w(0.21, 0.47);
  final hipL = w(-0.1, -0.02), hipR = w(0.1, -0.02);
  final kneeL = w(-0.13, -0.47 + bend * 0.1, -0.12 * bend);
  final kneeR = w(0.13, -0.47 + bend * 0.1, -0.12 * bend);
  final footL = w(-0.15, -0.9 + bend * 0.16, 0.02);
  final footR = w(0.15, -0.9 + bend * 0.16, 0.02);

  (Vec3, Vec3) arm(Vec3 sh, Vec3? target, double side) {
    if (target != null) {
      final armLen = 0.62 * k;
      final d = target - sh;
      final l = d.length;
      final hand = l <= armLen || l < 1e-9 ? target : sh + d * (armLen / l);
      // Dirsek hafifçe dışa bükük.
      final out = Vec3(side * c, -side * s, 0) * (0.05 * k);
      return ((sh + hand) * 0.5 + out, hand);
    }
    return switch (p.arms) {
      ArmStyle.guard => (w(side * 0.24, 0.17, -0.05), w(side * 0.05, -0.03, -0.14)),
      ArmStyle.ready => (w(side * 0.36, 0.22, -0.1), w(side * 0.42, 0.25, -0.32)),
      ArmStyle.up => (w(side * 0.3, 0.77, -0.02), w(side * 0.38, 1.05, -0.04)),
      ArmStyle.head => (w(side * 0.36, 0.72, -0.08), w(side * 0.1, 0.86, -0.06)),
    };
  }

  final (elL, haL) = arm(shL, p.handL, -1);
  final (elR, haR) = arm(shR, p.handR, 1);
  final toe = Vec3(0, 0, -0.14 * k);
  final handR0 = keeper ? 0.085 : 0.048;

  final bones = <Bone>[
    Bone(w(0, 0.06), w(0, 0.38), 0.155 * k, Part.torso),
    Bone(neck, w(0, 0.6), 0.06 * k, Part.neck),
    Bone(headC, headC, 0.122 * k, Part.head),
    Bone(shL, elL, 0.062 * k, Part.upperArm),
    Bone(elL, haL, 0.046 * k, Part.forearm),
    Bone(haL, haL, handR0 * k, Part.hand),
    Bone(shR, elR, 0.062 * k, Part.upperArm),
    Bone(elR, haR, 0.046 * k, Part.forearm),
    Bone(haR, haR, handR0 * k, Part.hand),
    Bone(hipL, kneeL, 0.078 * k, Part.thigh),
    Bone(kneeL, footL, 0.056 * k, Part.shin),
    Bone(footL, footL + toe, 0.045 * k, Part.foot),
    Bone(hipR, kneeR, 0.078 * k, Part.thigh),
    Bone(kneeR, footR, 0.056 * k, Part.shin),
    Bone(footR, footR + toe, 0.045 * k, Part.foot),
    // Omuz ve kalça genişliği (göğüs ve şort).
    Bone(w(-0.14, 0.39), w(0.14, 0.39), 0.115 * k, Part.torso),
    Bone(w(-0.1, 0.2), w(0.1, 0.2), 0.13 * k, Part.torso),
    Bone(w(-0.08, 0.02), w(0.08, 0.02), 0.115 * k, Part.thigh),
  ];
  return liftAboveGround(bones);
}

/// Hiçbir kemik yerin altına girmesin.
List<Bone> liftAboveGround(List<Bone> bones) {
  var low = double.infinity;
  for (final b in bones) {
    low = math.min(low, math.min(b.a.y, b.b.y) - b.r);
  }
  if (low >= 0) return bones;
  final up = Vec3(0, -low, 0);
  return [for (final b in bones) Bone(b.a + up, b.b + up, b.r, b.part)];
}

/// Boss zürafa: dört bacak, gövde, uzun boyun, baş, boynuzcuklar.
/// [sway] boynun yana salınımı (m), [droop] gol yiyince boynun düşmesi (0..1).
List<Bone> buildGiraffe(Vec3 feet,
    {double sway = 0, double droop = 0, double hop = 0, double dir = 1}) {
  // Zürafa barajda yan durur (gövdesi x boyunca), başını topa çevirir.
  final x = feet.x, z = feet.z, y0 = hop;
  final neckBase = Vec3(x + 0.42 * dir, y0 + 1.85, z);
  final headUp = 2.95 - droop * 0.55;
  final head = Vec3(x + (0.55 + sway) * dir, y0 + headUp, z - 0.12 - droop * 0.2);
  return [
    for (final (dx, dz) in const [(-0.42, -0.14), (-0.42, 0.14), (0.4, -0.14), (0.4, 0.14)])
      Bone(Vec3(x + dx * dir, y0 + 0.05, z + dz), Vec3(x + dx * 0.92 * dir, y0 + 1.42, z + dz * 0.8), 0.055,
          Part.hide),
    Bone(Vec3(x - 0.42 * dir, y0 + 1.58, z), Vec3(x + 0.38 * dir, y0 + 1.72, z), 0.29, Part.torso),
    Bone(Vec3(x - 0.62 * dir, y0 + 1.62, z), Vec3(x - 0.78 * dir, y0 + 1.1, z), 0.03, Part.hide), // kuyruk
    Bone(neckBase, head - const Vec3(0, 0.12, 0), 0.1, Part.hide),
    Bone(head, head, 0.15, Part.head),
    Bone(head, head + const Vec3(0, -0.1, -0.2), 0.085, Part.head),
    Bone(head + const Vec3(-0.06, 0.12, 0), head + const Vec3(-0.08, 0.26, 0), 0.025, Part.horn),
    Bone(head + const Vec3(0.06, 0.12, 0), head + const Vec3(0.08, 0.26, 0), 0.025, Part.horn),
  ];
}
