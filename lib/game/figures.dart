import 'dart:math' as math;
import 'dart:ui';

import '../physics/vec3.dart';
import 'kits.dart';
import 'projector.dart';

const _skins = [
  Color(0xFFF1C27D), Color(0xFFC68642), Color(0xFFE0AC69),
  Color(0xFF8D5524), Color(0xFFFFDBAC), Color(0xFF5C3A21),
];
const _hairs = [
  Color(0xFF2B1B10), Color(0xFF111111), Color(0xFF6B4423), Color(0xFFD9B26F),
];

/// Kalın, yuvarlak uçlu bir uzuv: önce koyu kenar, sonra renk, sonra ışık.
void _limb(Canvas c, Offset a, Offset b, double width, Color color) {
  final p = Paint()
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  c.drawLine(a, b, p
    ..color = shade(color, -0.35)
    ..strokeWidth = width + math.max(1.2, width * 0.12));
  c.drawLine(a, b, p
    ..color = color
    ..strokeWidth = width);
  final off = Offset(-width * 0.18, 0);
  c.drawLine(a + off, b + off, p
    ..color = shade(color, 0.28).withValues(alpha: 0.55)
    ..strokeWidth = width * 0.3);
}

void _groundShadow(Canvas c, Projector pr, Vec3 at, double halfW, double halfD, double alpha) {
  final a = pr.project(Vec3(at.x - halfW, 0, at.z));
  final b = pr.project(Vec3(at.x + halfW, 0, at.z));
  final f = pr.project(Vec3(at.x, 0, at.z - halfD));
  final k = pr.project(Vec3(at.x, 0, at.z + halfD));
  c.drawOval(
    Rect.fromLTRB(a.dx, k.dy, b.dx, f.dy),
    Paint()
      ..color = Color.fromRGBO(0, 0, 0, alpha)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
  );
}

void _head(Canvas c, Offset center, double r, Color skin, Color hair) {
  c.drawCircle(center, r + 1, Paint()..color = shade(skin, -0.4));
  c.drawCircle(center, r, Paint()..color = skin);
  // Saç: başın üst yarısı.
  c.drawArc(Rect.fromCircle(center: center, radius: r * 1.02), math.pi * 1.05, math.pi * 0.9, true,
      Paint()..color = hair);
  // Işık.
  c.drawCircle(center.translate(-r * 0.35, -r * 0.1), r * 0.28,
      Paint()..color = const Color(0x33FFFFFF));
}

/// Barajdaki oyuncunun o anki hâli.
enum WallPose {
  /// Bekliyor: nefes alır, ağırlığını hafifçe bir ayaktan ötekine verir.
  idle,

  /// Top yaklaşıyor: büzülür, başını yana çevirir.
  flinch,

  /// Gol yedi: elleri başında.
  despair,

  /// Topu durdurdu ya da top dışarı gitti: kollar havada zıplar.
  cheer,
}

/// Kaleci: beklerken parmak ucunda yaylanır, atlarken gövdesi yana yatar,
/// kurtarınca kollarını kaldırır.
void drawKeeper(
  Canvas c,
  Projector pr, {
  required double x,
  required double z,
  required double lean,
  double time = 0,
  bool ready = false,
  bool cheer = false,
}) {
  final angle = lean * 1.1;
  // Beklerken parmak ucunda yaylanma.
  final bob = ready ? 0.035 * (math.sin(time * 7) + 1) : 0.0;
  final hop = cheer ? 0.25 * math.sin(time * 9).abs() : 0.0;
  final feet = Vec3(x, bob + hop, z);
  Offset body(double up, double side) => pr.project(Vec3(
        feet.x + math.sin(angle) * up + math.cos(angle) * side,
        math.max(0, feet.y + math.cos(angle) * up - math.sin(angle) * side),
        feet.z,
      ));
  final ppm = pr.ppm(feet);
  const kit = Kit.keeper;
  const skin = Color(0xFFE0AC69);

  _groundShadow(c, pr, Vec3(x + math.sin(angle) * 0.6, 0, z), 0.55 + lean.abs() * 0.5, 0.25,
      0.28 - (bob + hop) * 0.3);

  // Hazır duruşta dizler hafif bükük.
  final knee = ready ? 0.24 : 0.19;
  for (final s in const [-1.0, 1.0]) {
    _limb(c, body(0.08, s * 0.26), body(0.5, s * knee), 0.15 * ppm, kit.socks);
    _limb(c, body(0.5, s * knee), body(0.92, s * 0.11), 0.18 * ppm, kit.shorts);
    c.drawOval(Rect.fromCenter(center: body(0.03, s * 0.28), width: 0.2 * ppm, height: 0.09 * ppm),
        Paint()..color = const Color(0xFF111111));
  }
  _limb(c, body(0.98, 0), body(1.44, 0), 0.42 * ppm, kit.shirt);
  // Kollar: beklerken önde ve açık, atlarken/sevinirken yukarıda.
  final armsHigh = cheer || lean.abs() > 0.15 || !ready;
  for (final s in const [-1.0, 1.0]) {
    final wave = ready ? 0.05 * math.sin(time * 3 + s) : 0.0;
    final elbow = armsHigh ? body(1.78, s * 0.45) : body(1.3, s * (0.5 + wave));
    final hand = armsHigh ? body(2.08, s * (cheer ? 0.45 : 0.58)) : body(1.45, s * (0.68 + wave));
    _limb(c, body(1.45, s * 0.2), elbow, 0.12 * ppm, kit.shirt);
    _limb(c, elbow, hand, 0.11 * ppm, kit.shirt);
    c.drawCircle(hand, 0.085 * ppm, Paint()..color = const Color(0xFF222222));
    c.drawCircle(hand, 0.075 * ppm, Paint()..color = const Color(0xFFFF7A1A));
  }
  _limb(c, body(1.48, 0), body(1.56, 0), 0.1 * ppm, skin);
  _head(c, body(1.72, 0), 0.12 * ppm, skin, _hairs[0]);
}

/// Baraj oyuncusu: yüzü topa (kameraya) dönük.
/// [time] saniye; her oyuncu kendi ritminde hareket eder.
void drawWallPlayer(
  Canvas c,
  Projector pr,
  Vec3 feet,
  double height,
  Kit kit,
  int index, {
  double time = 0,
  WallPose pose = WallPose.idle,
}) {
  final ppm = pr.ppm(feet);
  final phase = index * 1.7;
  final skin = _skins[(index * 5 + 2) % _skins.length];
  final hair = _hairs[(index * 3 + 1) % _hairs.length];

  // Duruşa göre: boy, gövde kayması, zıplama.
  var k = height / 1.85;
  var sway = 0.0, lift = 0.0, headTurn = 0.0;
  switch (pose) {
    case WallPose.idle:
      k *= 1 + 0.012 * math.sin(time * 2.2 + phase); // nefes
      sway = 0.03 * math.sin(time * 0.9 + phase); // ağırlık aktarma
    case WallPose.flinch:
      k *= 0.93;
      headTurn = index.isEven ? 0.06 : -0.06;
    case WallPose.despair:
      sway = 0.02 * math.sin(time * 1.5 + phase);
    case WallPose.cheer:
      lift = 0.18 * math.sin(time * 8 + phase).abs();
  }
  Offset at(double up, double side) =>
      pr.project(Vec3(feet.x + side + sway * up / 1.85, lift + up * k, feet.z));

  _groundShadow(c, pr, feet, 0.32, 0.2, 0.3 - lift);

  for (final s in const [-1.0, 1.0]) {
    _limb(c, at(0.08, s * 0.12), at(0.48, s * 0.11), 0.13 * ppm, kit.socks);
    _limb(c, at(0.48, s * 0.11), at(0.62, s * 0.11), 0.13 * ppm, skin);
    _limb(c, at(0.62, s * 0.11), at(0.92, s * 0.1), 0.17 * ppm, kit.shorts);
    c.drawOval(Rect.fromCenter(center: at(0.03, s * 0.13), width: 0.18 * ppm, height: 0.08 * ppm),
        Paint()..color = const Color(0xFF111111));
  }
  _limb(c, at(1.0, 0), at(1.42, 0), 0.4 * ppm, kit.shirt);

  for (final s in const [-1.0, 1.0]) {
    final shoulder = at(1.45, s * 0.21);
    final (Offset elbow, Offset hand) = switch (pose) {
      // Eller önde birleşir (topa karşı korunma).
      WallPose.idle || WallPose.flinch => (at(1.12, s * 0.2), at(0.92, s * 0.04)),
      // Eller başta.
      WallPose.despair => (at(1.78, s * 0.34), at(1.82, s * 0.1)),
      // Kollar havada, sallanır.
      WallPose.cheer => (
          at(1.78, s * 0.3),
          at(2.12 + 0.05 * math.sin(time * 10 + s), s * 0.4),
        ),
    };
    _limb(c, shoulder, elbow, 0.11 * ppm, kit.shirt);
    _limb(c, elbow, hand, 0.1 * ppm, skin);
  }
  _limb(c, at(1.47, 0), at(1.55, 0), 0.1 * ppm, skin);
  _head(c, at(1.71, headTurn), 0.115 * ppm, skin, hair);

  // Elleri başta olunca eller başın önünde görünsün.
  if (pose == WallPose.despair) {
    for (final s in const [-1.0, 1.0]) {
      c.drawCircle(at(1.82, s * 0.1), 0.055 * ppm, Paint()..color = skin);
    }
  }
}
