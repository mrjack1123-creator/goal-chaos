import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../physics/camera.dart';
import '../physics/free_kick.dart';
import '../physics/vec3.dart';
import 'inkick_game.dart';
import 'kits.dart';
import 'projector.dart';

/// Arka plan: gökyüzü, tribün, hareketli seyirciler, panolar, çim, çizgiler.
///
/// Durağan parçalar kamera değişince bir kez çizilip resim olarak saklanır.
/// Seyirciler [crowdGroups] gruba ayrılır; her grup ayrı resimdir ve
/// tribün coşkusuna göre farklı zamanlarda zıplar. Coşku yüksekken
/// "kollar havada" resimleri kullanılır, tribünde flaşlar patlar.
class StadiumBackdrop extends Component with HasGameReference<InkickGame> {
  static const crowdGroups = 4;

  Camera? _builtFor;
  Picture? _back, _front;
  final List<Picture> _calm = [], _wild = [];
  double _crowdPpm = 20;
  Rect _standRect = Rect.zero;

  double _time = 0;
  final _rng = math.Random();
  final List<_Flash> _flashes = [];

  void _rebuild(Camera cam) {
    _disposeAll();
    final s = game.setup;
    final size = Size(game.size.x, game.size.y);
    _back = _record((c) => _paintBack(c, cam, s, size));
    for (var g = 0; g < crowdGroups; g++) {
      _calm.add(_record((c) => _paintCrowd(c, cam, s, size, g, wild: false)));
      _wild.add(_record((c) => _paintCrowd(c, cam, s, size, g, wild: true)));
    }
    _front = _record((c) => _paintFront(c, cam, s, size));
    final standZ = s.distance + _standGap;
    _crowdPpm = cam.pixelsPerMeter(Vec3(0, _baseY, standZ + 6));
    final bottom = cam.project(Vec3(0, _baseY, standZ)).dy;
    _standRect = Rect.fromLTRB(0, 0, size.width, bottom);
    _builtFor = cam;
  }

  Picture _record(void Function(Canvas) paint) {
    final rec = PictureRecorder();
    paint(Canvas(rec));
    return rec.endRecording();
  }

  @override
  void update(double dt) {
    _time += dt;
    final e = game.crowdEnergy;
    // Coşku yüksekken tribünde fotoğraf flaşları.
    if (e > 0.55 && _rng.nextDouble() < (e - 0.5) * dt * 60) {
      _flashes.add(_Flash(
        Offset(_rng.nextDouble() * _standRect.width,
            _rng.nextDouble() * _standRect.bottom),
      ));
    }
    for (final f in _flashes) {
      f.age += dt;
    }
    _flashes.removeWhere((f) => f.age > 0.18);
  }

  /// Bir grubun bu andaki zıplaması (piksel, yukarı artı).
  double _bounce(int g, double energy) {
    final phase = g * 2 * math.pi / crowdGroups;
    final freq = 1.6 + energy * 1.4; // coştukça hızlanır
    final wave = math.sin(_time * freq * 2 * math.pi + phase);
    final amp = (0.04 + energy * 0.32) * _crowdPpm;
    return amp * (energy > 0.45 ? wave.abs() : (wave + 1) / 2);
  }

  @override
  void render(Canvas canvas) {
    final cam = game.camera3d;
    if (!identical(cam, _builtFor) || _back == null) _rebuild(cam);

    canvas.drawPicture(_back!);
    final energy = game.crowdEnergy;
    final wild = energy > 0.5;
    for (var g = 0; g < crowdGroups; g++) {
      canvas.save();
      canvas.translate(0, -_bounce(g, energy));
      canvas.drawPicture(wild ? _wild[g] : _calm[g]);
      canvas.restore();
    }
    final flash = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final f in _flashes) {
      flash.color = Color.fromRGBO(255, 255, 255, 1 - f.age / 0.18);
      canvas.drawCircle(f.pos, 3.5, flash);
    }
    canvas.drawPicture(_front!);
  }

  void _disposeAll() {
    _back?.dispose();
    _front?.dispose();
    for (final p in [..._calm, ..._wild]) {
      p.dispose();
    }
    _calm.clear();
    _wild.clear();
    _back = _front = null;
  }

  @override
  void onRemove() {
    _disposeAll();
    super.onRemove();
  }
}

class _Flash {
  final Offset pos;
  double age = 0;
  _Flash(this.pos);
}

// Tribün ölçüleri.
const _standGap = 11.0; // kale çizgisinden tribüne
const _rows = 30;
const _rise = 0.45, _depth = 0.85, _baseY = 1.6;
const _halfX = 45.0;

// Renkler (güneşli öğleden sonra).
const _skyTop = Color(0xFF2E7BD6);
const _skyLow = Color(0xFFA8DBF7);
const _grassA = Color(0xFF3E9F3B);
const _grassB = Color(0xFF4DB246);

void _paintBack(Canvas c, Camera cam, FreeKickSetup s, Size size) {
  final pr = Projector(cam);
  final w = size.width, h = size.height;
  final horizon = cam.principalY;

  c.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = Gradient.linear(
        Offset.zero,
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

  final standZ = s.distance + _standGap;
  pr.fillPolygon(c, [
    Vec3(-_halfX, _baseY, standZ),
    Vec3(_halfX, _baseY, standZ),
    Vec3(_halfX, _baseY + _rise * _rows, standZ + _depth * _rows),
    Vec3(-_halfX, _baseY + _rise * _rows, standZ + _depth * _rows),
  ], Paint()..color = const Color(0xFF2A3550));
  final step = Paint()..color = const Color(0xFF3B4870);
  for (var r = 0; r < _rows; r++) {
    final y = _baseY + _rise * r, z = standZ + _depth * r;
    pr.fillPolygon(c, [
      Vec3(-_halfX, y, z), Vec3(_halfX, y, z), Vec3(_halfX, y + 0.06, z), Vec3(-_halfX, y + 0.06, z),
    ], step);
  }
}

const _crowdColors = [
  Color(0xFFE53935), Color(0xFF1E88E5), Color(0xFFFDD835), Color(0xFFFFFFFF),
  Color(0xFF43A047), Color(0xFFFF7043), Color(0xFF8E24AA), Color(0xFFEC407A),
  Color(0xFF26C6DA), Color(0xFF212121),
];
const _skins = [
  Color(0xFFF1C27D), Color(0xFFE0AC69), Color(0xFFC68642),
  Color(0xFF8D5524), Color(0xFFFFDBAC), Color(0xFF5C3A21),
];

/// Bir seyirci grubunu çizer. Tüm gruplar aynı rastgele diziyi izler,
/// böylece her taraftarın rengi ve yeri iki çizimde de aynı kalır.
void _paintCrowd(Canvas c, Camera cam, FreeKickSetup s, Size size, int group, {required bool wild}) {
  final pr = Projector(cam);
  final w = size.width;
  final standZ = s.distance + _standGap;
  final rng = math.Random(7);
  final body = Paint();
  final arm = Paint()..strokeCap = StrokeCap.round;
  var index = 0;
  // Arkadan öne: öndeki sıra arkadakinin altını kapatır.
  for (var r = _rows - 1; r >= 0; r--) {
    final y = _baseY + _rise * r, z = standZ + _depth * r;
    final ppm = pr.ppm(Vec3(0, y, z));
    for (var x = -_halfX; x < _halfX; x += 0.62) {
      final empty = rng.nextDouble() < 0.06;
      final jx = x + rng.nextDouble() * 0.2;
      final shirt = _crowdColors[rng.nextInt(_crowdColors.length)];
      final skin = _skins[rng.nextInt(_skins.length)];
      final temper = rng.nextDouble(); // ne kadar kolay coşar
      final g = rng.nextInt(StadiumBackdrop.crowdGroups);
      index++;
      if (empty || g != group) continue;
      final base = pr.project(Vec3(jx, y, z));
      if (base.dx < -20 || base.dx > w + 20 || base.dy < -60) continue;

      final bw = 0.44 * ppm, bh = 0.55 * ppm;
      final head = base.translate(0, -bh - 0.12 * ppm);
      final armsUp = wild ? temper < 0.8 : temper < 0.2;
      if (armsUp) {
        arm
          ..color = shirt
          ..strokeWidth = math.max(1, 0.1 * ppm);
        // Coşkulu hâlde kollar daha yukarıda ve açık.
        final spread = wild ? 0.95 : 0.8, lift = wild ? 0.42 : 0.3;
        final l = head.translate(-bw * spread, -lift * ppm);
        final rr = head.translate(bw * spread, -lift * ppm);
        c.drawLine(base.translate(-bw / 2, -bh * 0.9), l, arm);
        c.drawLine(base.translate(bw / 2, -bh * 0.9), rr, arm);
        body.color = skin;
        c.drawCircle(l, 0.06 * ppm, body);
        c.drawCircle(rr, 0.06 * ppm, body);
      }
      body.color = shirt;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(base.dx - bw / 2, base.dy - bh, bw, bh),
          Radius.circular(bw * 0.35),
        ),
        body,
      );
      body.color = skin;
      c.drawCircle(head, 0.12 * ppm, body);
      // Coşkulu hâlde bazıları atkı sallar (bayrak renkli değil, rastgele).
      if (wild && index % 9 == 0) {
        final scarf = Paint()
          ..color = _crowdColors[(index ~/ 9) % _crowdColors.length]
          ..strokeWidth = math.max(1.5, 0.12 * ppm)
          ..strokeCap = StrokeCap.round;
        final top = head.translate(0, -0.55 * ppm);
        c.drawLine(top.translate(-bw, 0), top.translate(bw, -0.1 * ppm), scarf);
      }
    }
  }
}

void _paintFront(Canvas c, Camera cam, FreeKickSetup s, Size size) {
  final pr = Projector(cam);
  final d = s.distance;
  final w = size.width, h = size.height;
  final standZ = d + _standGap;

  // Tribünün ön duvarı.
  pr.fillPolygon(c, [
    Vec3(-_halfX, 0, standZ), Vec3(_halfX, 0, standZ), Vec3(_halfX, _baseY, standZ), Vec3(-_halfX, _baseY, standZ),
  ], Paint()..color = const Color(0xFF1E2740));

  // Çim: taban, sonra biçme şeritleri.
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
  pr.fillPolygon(c, [
    Vec3(-60, 0, d + 5.5), Vec3(60, 0, d + 5.5), Vec3(60, 0, standZ), Vec3(-60, 0, standZ),
  ], Paint()..color = const Color(0xFF2E7A33));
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

  // Saha çizgileri.
  final line = Paint()..color = const Color(0xEEFFFFFF);
  const lw = 0.12;
  pr.groundLine(c, Vec3(-40, 0, d), Vec3(40, 0, d), lw, line);
  for (final (hw, depthBox) in const [(20.16, 16.5), (9.16, 5.5)]) {
    pr.groundLine(c, Vec3(-hw, 0, d), Vec3(-hw, 0, d - depthBox), lw, line);
    pr.groundLine(c, Vec3(hw, 0, d), Vec3(hw, 0, d - depthBox), lw, line);
    pr.groundLine(c, Vec3(-hw, 0, d - depthBox), Vec3(hw, 0, d - depthBox), lw, line);
  }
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

  // Reklamsız panolar.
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
