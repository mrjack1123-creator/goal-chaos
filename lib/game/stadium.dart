import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../physics/camera.dart';
import '../physics/free_kick.dart';
import '../physics/vec3.dart';
import 'inkick_game.dart';
import 'kits.dart';
import 'projector.dart';

/// Sabit arka plan: gökyüzü, tribün ve seyirciler, reklamsız panolar,
/// biçilmiş çim ve saha çizgileri. Kamera değişince bir kez çizilip
/// resim olarak saklanır; her karede yalnızca bu resim basılır.
class StadiumBackdrop extends Component with HasGameReference<InkickGame> {
  Camera? _builtFor;
  Picture? _picture;

  @override
  void render(Canvas canvas) {
    final cam = game.camera3d;
    if (!identical(cam, _builtFor) || _picture == null) {
      _picture?.dispose();
      final rec = PictureRecorder();
      paintStadium(Canvas(rec), cam, game.setup, Size(game.size.x, game.size.y));
      _picture = rec.endRecording();
      _builtFor = cam;
    }
    canvas.drawPicture(_picture!);
  }

  @override
  void onRemove() {
    _picture?.dispose();
    _picture = null;
    super.onRemove();
  }
}

// Gökyüzü ve çim renkleri (güneşli öğleden sonra).
const _skyTop = Color(0xFF2E7BD6);
const _skyLow = Color(0xFFA8DBF7);
const _grassA = Color(0xFF3E9F3B);
const _grassB = Color(0xFF4DB246);

void paintStadium(Canvas c, Camera cam, FreeKickSetup s, Size size) {
  final pr = Projector(cam);
  final d = s.distance;
  final w = size.width, h = size.height;
  final horizon = cam.principalY;

  // 1) Gökyüzü.
  c.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = Gradient.linear(
        const Offset(0, 0),
        Offset(0, math.max(horizon, 40)),
        [_skyTop, _skyLow],
      ),
  );
  final cloud = Paint()
    ..color = const Color(0xCCFFFFFF)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  for (final (fx, fy, r) in const [(0.2, 0.25, 34.0), (0.32, 0.18, 26.0), (0.75, 0.3, 40.0), (0.88, 0.22, 24.0)]) {
    c.drawOval(
      Rect.fromCenter(center: Offset(w * fx, horizon * fy), width: r * 3, height: r),
      cloud,
    );
  }

  // 2) Tribün (kalenin arkasında, basamak basamak yükselir).
  const halfX = 45.0;
  final standZ = d + 11.0;
  const rows = 30;
  const rise = 0.45, depth = 0.85, baseY = 1.6;
  pr.fillPolygon(c, [
    Vec3(-halfX, baseY, standZ),
    Vec3(halfX, baseY, standZ),
    Vec3(halfX, baseY + rise * rows, standZ + depth * rows),
    Vec3(-halfX, baseY + rise * rows, standZ + depth * rows),
  ], Paint()..color = const Color(0xFF2A3550));

  final rng = math.Random(7);
  const crowdColors = [
    Color(0xFFE53935), Color(0xFF1E88E5), Color(0xFFFDD835), Color(0xFFFFFFFF),
    Color(0xFF43A047), Color(0xFFFF7043), Color(0xFF8E24AA), Color(0xFFEC407A),
    Color(0xFF26C6DA), Color(0xFF212121),
  ];
  const skins = [
    Color(0xFFF1C27D), Color(0xFFE0AC69), Color(0xFFC68642),
    Color(0xFF8D5524), Color(0xFFFFDBAC), Color(0xFF5C3A21),
  ];
  final body = Paint();
  final step = Paint()..color = const Color(0xFF3B4870);
  // Arkadan öne doğru: öndeki sıra arkadakinin altını kapatır.
  for (var r = rows - 1; r >= 0; r--) {
    final y = baseY + rise * r, z = standZ + depth * r;
    pr.fillPolygon(c, [
      Vec3(-halfX, y, z),
      Vec3(halfX, y, z),
      Vec3(halfX, y + 0.06, z),
      Vec3(-halfX, y + 0.06, z),
    ], step);
    final ppm = pr.ppm(Vec3(0, y, z));
    for (var x = -halfX; x < halfX; x += 0.62) {
      if (rng.nextDouble() < 0.06) continue; // boş koltuk
      final jx = x + rng.nextDouble() * 0.2;
      final base = pr.project(Vec3(jx, y, z));
      if (base.dx < -20 || base.dx > w + 20 || base.dy < -30) continue;
      final bw = 0.44 * ppm, bh = 0.55 * ppm;
      body.color = crowdColors[rng.nextInt(crowdColors.length)];
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(base.dx - bw / 2, base.dy - bh, bw, bh),
          Radius.circular(bw * 0.35),
        ),
        body,
      );
      final skin = skins[rng.nextInt(skins.length)];
      final head = base.translate(0, -bh - 0.12 * ppm);
      if (rng.nextDouble() < 0.22) {
        // Kollarını kaldırmış taraftar.
        final arm = Paint()
          ..color = skin
          ..strokeWidth = math.max(1, 0.09 * ppm)
          ..strokeCap = StrokeCap.round;
        c.drawLine(base.translate(-bw / 2, -bh * 0.9), head.translate(-bw * 0.8, -0.3 * ppm), arm);
        c.drawLine(base.translate(bw / 2, -bh * 0.9), head.translate(bw * 0.8, -0.3 * ppm), arm);
      }
      body.color = skin;
      c.drawCircle(head, 0.12 * ppm, body);
    }
  }
  // Tribünün ön duvarı.
  pr.fillPolygon(c, [
    Vec3(-halfX, 0, standZ),
    Vec3(halfX, 0, standZ),
    Vec3(halfX, baseY, standZ),
    Vec3(-halfX, baseY, standZ),
  ], Paint()..color = const Color(0xFF1E2740));

  // 3) Çim: önce taban, sonra biçme şeritleri.
  final nearZ = cam.pos.z + 1;
  pr.fillPolygon(c, [
    Vec3(-60, 0, nearZ), Vec3(60, 0, nearZ), Vec3(60, 0, standZ), Vec3(-60, 0, standZ),
  ], Paint()..color = _grassA);
  final stripe = Paint()..color = _grassB;
  const band = 4.0;
  for (var z = d - band * 12; z < d + 6; z += band * 2) {
    final z0 = math.max(z, nearZ), z1 = math.min(z + band, d + 6);
    if (z1 <= z0) continue;
    pr.fillPolygon(c, [
      Vec3(-60, 0, z0), Vec3(60, 0, z0), Vec3(60, 0, z1), Vec3(-60, 0, z1),
    ], stripe);
  }
  // Panoların arkasındaki koyu şerit.
  pr.fillPolygon(c, [
    Vec3(-60, 0, d + 5.5), Vec3(60, 0, d + 5.5), Vec3(60, 0, standZ), Vec3(-60, 0, standZ),
  ], Paint()..color = const Color(0xFF2E7A33));
  // Uzak çimi hafifçe gölgele, yakını aydınlat (derinlik hissi).
  final goalRow = cam.project(Vec3(0, 0, d + 6)).dy;
  c.drawRect(
    Rect.fromLTRB(0, goalRow, w, h),
    Paint()
      ..shader = Gradient.linear(
        Offset(0, goalRow),
        Offset(0, h),
        [const Color(0x33002200), const Color(0x00000000), const Color(0x1AFFFFAA)],
        [0, 0.5, 1],
      ),
  );

  // 4) Saha çizgileri.
  final line = Paint()..color = const Color(0xEEFFFFFF);
  const lw = 0.12;
  pr.groundLine(c, Vec3(-40, 0, d), Vec3(40, 0, d), lw, line);
  for (final (hw, depthBox) in const [(20.16, 16.5), (9.16, 5.5)]) {
    pr.groundLine(c, Vec3(-hw, 0, d), Vec3(-hw, 0, d - depthBox), lw, line);
    pr.groundLine(c, Vec3(hw, 0, d), Vec3(hw, 0, d - depthBox), lw, line);
    pr.groundLine(c, Vec3(-hw, 0, d - depthBox), Vec3(hw, 0, d - depthBox), lw, line);
  }
  // Penaltı noktası ve yayı.
  final spot = Vec3(0, 0, d - 11);
  pr.fillPolygon(c, [
    for (var i = 0; i < 16; i++)
      Vec3(math.cos(i / 16 * 2 * math.pi) * 0.12, 0.005, spot.z + math.sin(i / 16 * 2 * math.pi) * 0.12),
  ], line);
  final maxA = math.acos(5.5 / 9.15);
  Vec3 arc(double a) => Vec3(9.15 * math.sin(a), 0, spot.z - 9.15 * math.cos(a));
  for (var i = 0; i < 20; i++) {
    final a0 = -maxA + 2 * maxA * i / 20, a1 = -maxA + 2 * maxA * (i + 1) / 20;
    pr.groundLine(c, arc(a0), arc(a1), lw, line);
  }

  // 5) Reklamsız panolar (kalenin arkasında, renkli).
  const boards = [
    Color(0xFF1E88E5), Color(0xFFFDD835), Color(0xFFE53935), Color(0xFF43A047), Color(0xFFFF7043),
  ];
  final bz = d + 5.0;
  for (var i = 0; i < 14; i++) {
    final x0 = -42 + i * 6.0, x1 = x0 + 5.9;
    final col = boards[i % boards.length];
    pr.fillPolygon(c, [Vec3(x0, 0, bz), Vec3(x1, 0, bz), Vec3(x1, 0.9, bz), Vec3(x0, 0.9, bz)],
        Paint()..color = shade(col, -0.15));
    pr.fillPolygon(c, [Vec3(x0, 0.55, bz), Vec3(x1, 0.55, bz), Vec3(x1, 0.9, bz), Vec3(x0, 0.9, bz)],
        Paint()..color = col);
    pr.fillPolygon(c, [Vec3(x0, 0.84, bz), Vec3(x1, 0.84, bz), Vec3(x1, 0.9, bz), Vec3(x0, 0.9, bz)],
        Paint()..color = const Color(0x66FFFFFF));
  }
}
