import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/text.dart';
import 'package:flutter/painting.dart' show TextStyle, FontWeight;

import '../physics/ball.dart';
import '../physics/camera.dart';
import '../physics/free_kick.dart';
import '../physics/shot_fitter.dart';
import '../physics/vec3.dart';
import 'sketch.dart';

enum Phase { aiming, flying, result }

/// Deneme sahnesi: çiz → vur → sonuç. Menüler ve bölümler sonraki adımlarda.
class InkickGame extends FlameGame {
  /// Kaynayan çizgi tohumu; saniyede ~8 kez değişir.
  int boilSeed = 0;
  double _boilTimer = 0;

  final _rng = math.Random();
  FreeKickSetup setup = FreeKickSetup.standard();
  late Camera camera3d;

  Phase phase = Phase.aiming;
  FlightSim? sim;
  final List<Offset> stroke = [];
  double _resultTimer = 0;

  int shots = 0;
  int goals = 0;

  @override
  Color backgroundColor() => const Color(0xFFF7F3E8);

  @override
  Future<void> onLoad() async {
    add(PaperBackground());
    add(PitchView());
    add(Hud());
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    camera3d = Camera.forSetup(setup, size.x, size.y);
  }

  Offset get ballScreen => camera3d.project(sim?.ball.pos ?? setup.ballStart);

  void shoot() {
    final shot = ShotFitter(setup, camera3d).fit(stroke);
    if (shot == null) {
      stroke.clear();
      return;
    }
    sim = FlightSim(setup, shot);
    phase = Phase.flying;
    shots++;
  }

  void _nextKick({required bool newSpot}) {
    if (newSpot) {
      setup = FreeKickSetup.standard(
        ballX: (_rng.nextDouble() * 12 - 6),
        distance: 18 + _rng.nextDouble() * 9,
        wallCount: 3 + _rng.nextInt(3),
      );
      camera3d = Camera.forSetup(setup, size.x, size.y);
    }
    sim = null;
    stroke.clear();
    phase = Phase.aiming;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _boilTimer += dt;
    if (_boilTimer > 0.12) {
      _boilTimer = 0;
      boilSeed++;
    }

    final s = sim;
    if (s == null) return;
    if (phase == Phase.flying) {
      s.advance(math.min(dt, 0.25));
      if (s.outcome != null) {
        phase = Phase.result;
        _resultTimer = 0;
        if (s.outcome == Outcome.goal) goals++;
      }
    } else if (phase == Phase.result) {
      s.advance(math.min(dt, 0.25));
      _resultTimer += dt;
      if (_resultTimer > 2.0) {
        _nextKick(newSpot: s.outcome == Outcome.goal);
      }
    }
  }
}

/// Kareli matematik defteri kâğıdı.
class PaperBackground extends Component with HasGameReference<InkickGame> {
  static const _cell = 24.0;
  final _grid = Paint()
    ..color = const Color(0x443A7BD5)
    ..strokeWidth = 1;
  final _margin = Paint()
    ..color = const Color(0x88D9534F)
    ..strokeWidth = 1.5;

  @override
  void render(Canvas canvas) {
    final s = game.size;
    for (var x = 0.0; x < s.x; x += _cell) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.y), _grid);
    }
    for (var y = 0.0; y < s.y; y += _cell) {
      canvas.drawLine(Offset(0, y), Offset(s.x, y), _grid);
    }
    canvas.drawLine(Offset(_cell * 2, 0), Offset(_cell * 2, s.y), _margin);
  }
}

/// Saha, kale, kaleci, baraj, top ve çizilen eğri. Dokunmayı da bu alır.
class PitchView extends PositionComponent
    with DragCallbacks, HasGameReference<InkickGame> {
  static const _paper = Color(0xFFF7F3E8);

  final _pencil = Paint()
    ..color = const Color(0xFF333333)
    ..strokeWidth = 2.4
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _soft = Paint()
    ..color = const Color(0x77333333)
    ..strokeWidth = 1.3
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _net = Paint()
    ..color = const Color(0x44333333)
    ..strokeWidth = 1
    ..style = PaintingStyle.stroke;
  final _ink = Paint()
    ..color = const Color(0xFF1F4FA8)
    ..strokeWidth = 3.2
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _fill = Paint()..color = _paper;
  final _white = Paint()..color = const Color(0xFFFFFFFF);
  final _shadow = Paint()..color = const Color(0x30000000);

  bool _drawing = false;

  Camera get cam => game.camera3d;
  FreeKickSetup get setup => game.setup;
  int get seed => game.boilSeed;

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    this.size = size;
  }

  // ---------- Dokunma ----------

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (game.phase != Phase.aiming) return;
    final p = event.localPosition.toOffset();
    final ball = game.ballScreen;
    final r = BallPhysics.radius * cam.pixelsPerMeter(setup.ballStart);
    // Çizgi topun üstünden ya da hemen yanından başlamalı.
    if ((p - ball).distance > r + 40) return;
    _drawing = true;
    game.stroke
      ..clear()
      ..add(p);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (!_drawing) return;
    final p = event.localEndPosition.toOffset();
    if ((p - game.stroke.last).distance > 4) game.stroke.add(p);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (!_drawing) return;
    _drawing = false;
    game.shoot();
  }

  // ---------- Çizim ----------

  List<Offset> _line(Vec3 a, Vec3 b, {int n = 8}) =>
      [for (var i = 0; i <= n; i++) cam.project(a.lerp(b, i / n))];

  void _pencilLine(Canvas c, Vec3 a, Vec3 b, Paint p, int s, {int n = 8}) =>
      Sketch.pencilLine(c, _line(a, b, n: n), p, seed: s);

  @override
  void render(Canvas canvas) {
    _drawPitch(canvas);
    _drawGoalBack(canvas);
    _drawKeeper(canvas);
    _drawGoalFrame(canvas);

    final ballZ = game.sim?.ball.pos.z ?? 0;
    final ballBehindWall = ballZ > FreeKickSetup.wallDistance;
    if (ballBehindWall) {
      _drawTrail(canvas);
      _drawBall(canvas);
      _drawWall(canvas);
    } else {
      _drawWall(canvas);
      _drawTrail(canvas);
      _drawBall(canvas);
    }
    _drawStroke(canvas);
  }

  void _drawPitch(Canvas c) {
    final d = setup.distance;
    // Kale çizgisi, ceza sahası ve kale alanı.
    _pencilLine(c, Vec3(-30, 0, d), Vec3(30, 0, d), _soft, seed, n: 16);
    for (final box in const [(20.16, 16.5), (9.16, 5.5)]) {
      final hw = box.$1, depth = box.$2;
      _pencilLine(c, Vec3(-hw, 0, d), Vec3(-hw, 0, d - depth), _soft, seed + 1);
      _pencilLine(c, Vec3(hw, 0, d), Vec3(hw, 0, d - depth), _soft, seed + 2);
      _pencilLine(c, Vec3(-hw, 0, d - depth), Vec3(hw, 0, d - depth), _soft,
          seed + 3, n: 12);
    }
  }

  void _drawGoalBack(Canvas c) {
    final d = setup.distance;
    const hw = FreeKickSetup.goalHalfWidth, gh = FreeKickSetup.goalHeight;
    const nd = FreeKickSetup.netDepth;
    // Filenin arka yüzü.
    for (var x = -hw; x <= hw + 1e-6; x += 0.5) {
      c.drawLine(cam.project(Vec3(x, 0, d + nd)), cam.project(Vec3(x, gh * 0.85, d + nd)), _net);
    }
    for (var y = 0.0; y <= gh * 0.85 + 1e-6; y += 0.45) {
      c.drawLine(cam.project(Vec3(-hw, y, d + nd)), cam.project(Vec3(hw, y, d + nd)), _net);
    }
    // Üst ve yan fileler.
    for (final x in const [-hw, hw]) {
      c.drawLine(cam.project(Vec3(x, gh, d)), cam.project(Vec3(x, gh * 0.85, d + nd)), _net);
      c.drawLine(cam.project(Vec3(x, 0, d + nd)), cam.project(Vec3(x, 0, d)), _net);
    }
  }

  void _drawGoalFrame(Canvas c) {
    final d = setup.distance;
    const hw = FreeKickSetup.goalHalfWidth, gh = FreeKickSetup.goalHeight;
    _pencilLine(c, Vec3(-hw, 0, d), Vec3(-hw, gh, d), _pencil, seed + 10);
    _pencilLine(c, Vec3(-hw, gh, d), Vec3(hw, gh, d), _pencil, seed + 11, n: 12);
    _pencilLine(c, Vec3(hw, gh, d), Vec3(hw, 0, d), _pencil, seed + 12);
  }

  /// Kaleci: yüzü, forması, rengi olmayan karalama bir figür.
  void _drawKeeper(Canvas c) {
    final sim = game.sim;
    final d = setup.distance;
    final kx = sim?.keeperX ?? (-setup.ballX * 0.12).clamp(-1.0, 1.0);
    final lean = sim?.keeperLean ?? 0.0;
    final angle = lean * 1.1; // atlarken yana yatar
    final feet = Vec3(kx, 0, d - 0.3);
    Vec3 body(double up, double side) => Vec3(
          feet.x + math.sin(angle) * up + math.cos(angle) * side,
          math.max(0, math.cos(angle) * up - math.sin(angle) * side),
          feet.z,
        );
    final hip = body(0.95, 0), neck = body(1.55, 0), head = body(1.78, 0);
    final ppm = cam.pixelsPerMeter(feet);
    // Bacaklar, gövde, kollar (yukarı açık eller).
    _pencilLine(c, body(0, -0.22), hip, _pencil, seed + 20, n: 4);
    _pencilLine(c, body(0, 0.22), hip, _pencil, seed + 21, n: 4);
    _pencilLine(c, hip, neck, _pencil, seed + 22, n: 4);
    _pencilLine(c, neck, body(2.1, -0.55), _pencil, seed + 23, n: 4);
    _pencilLine(c, neck, body(2.1, 0.55), _pencil, seed + 24, n: 4);
    final hc = cam.project(head);
    c.drawCircle(hc, 0.13 * ppm, _fill);
    Sketch.pencilLine(
      c,
      [for (var i = 0; i <= 12; i++) hc + Offset.fromDirection(i / 12 * 2 * math.pi, 0.13 * ppm)],
      _pencil,
      seed: seed + 25,
      amplitude: 0.6,
    );
    // Eldivenler: iki küçük daire.
    for (final side in const [-0.55, 0.55]) {
      c.drawCircle(cam.project(body(2.1, side)), 0.07 * ppm, _pencil);
    }
  }

  /// Baraj: kâğıt renginde dolu, kalemle çizilmiş kapsüller (arkasını kapatır).
  void _drawWall(Canvas c) {
    const wz = FreeKickSetup.wallDistance;
    final ppm = cam.pixelsPerMeter(Vec3(setup.wallX, 0, wz));
    for (var i = 0; i < setup.wallCount; i++) {
      final x = setup.wallPlayerX(i);
      final base = cam.project(Vec3(x, 0, wz));
      final top = cam.project(Vec3(x, FreeKickSetup.wallHeight - 0.25, wz));
      final w = 0.46 * ppm;
      final rect = RRect.fromLTRBR(
        base.dx - w / 2, top.dy, base.dx + w / 2, base.dy, Radius.circular(w * 0.45));
      c.drawRRect(rect, _fill);
      final outline = [
        for (var k = 0; k <= 20; k++) _rrectPoint(rect, k / 20),
      ];
      Sketch.pencilLine(c, outline, _pencil, seed: seed + 30 + i, amplitude: 0.8);
      // Tarama.
      for (var h = rect.top + 8; h < rect.bottom - 4; h += 7) {
        c.drawLine(Offset(rect.left + 3, h + 3), Offset(rect.right - 3, h - 3), _net);
      }
      final head = cam.project(Vec3(x, FreeKickSetup.wallHeight - 0.1, wz));
      c.drawCircle(head, 0.12 * ppm, _fill);
      Sketch.pencilLine(
        c,
        [for (var k = 0; k <= 12; k++) head + Offset.fromDirection(k / 12 * 2 * math.pi, 0.12 * ppm)],
        _pencil,
        seed: seed + 40 + i,
        amplitude: 0.6,
      );
    }
  }

  Offset _rrectPoint(RRect r, double t) {
    // Basit: dikdörtgen çevresinde dolaş.
    final w = r.width, h = r.height, per = 2 * (w + h);
    var d = t * per;
    if (d < w) return Offset(r.left + d, r.top);
    d -= w;
    if (d < h) return Offset(r.right, r.top + d);
    d -= h;
    if (d < w) return Offset(r.right - d, r.bottom);
    d -= w;
    return Offset(r.left, r.bottom - d);
  }

  void _drawTrail(Canvas c) {
    final sim = game.sim;
    if (sim == null || sim.trail.length < 2) return;
    final pts = <Offset>[];
    for (var i = 0; i < sim.trail.length; i += 3) {
      pts.add(cam.project(sim.trail[i]));
    }
    pts.add(cam.project(sim.trail.last));
    Sketch.pencilLine(c, pts, _soft, seed: seed + 50, amplitude: 0.5);
  }

  void _drawBall(Canvas c) {
    final pos = game.sim?.ball.pos ?? setup.ballStart;
    final ppm = cam.pixelsPerMeter(pos);
    final r = BallPhysics.radius * ppm;
    final ground = cam.project(Vec3(pos.x, 0, pos.z));
    c.drawOval(
      Rect.fromCenter(center: ground, width: r * 2, height: r * 0.6),
      _shadow,
    );
    final center = cam.project(pos);
    c.drawCircle(center, r, _white);
    final ring = [
      for (var i = 0; i <= 24; i++) center + Offset.fromDirection(i / 24 * 2 * math.pi, r)
    ];
    final p = Paint()
      ..color = const Color(0xFF2B2B2B)
      ..strokeWidth = math.max(1.2, r * 0.1)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    Sketch.pencilLine(c, ring, p, seed: seed + 60, amplitude: math.min(0.7, r * 0.05));
    // Kendi desenimiz: dönen iki yay (falsoyu da gösterir).
    final spinAngle = (game.sim?.time ?? 0) * (game.sim?.ball.spin.y ?? 0) * 0.3;
    final arcRect = Rect.fromCircle(center: center, radius: r * 0.55);
    c.drawArc(arcRect, spinAngle, 2.0, false, p);
    c.drawArc(arcRect, spinAngle + math.pi, 2.0, false, p);
  }

  void _drawStroke(Canvas c) {
    if (game.stroke.length < 2) return;
    final faded = game.phase != Phase.aiming;
    final p = faded ? (Paint.from(_ink)..color = const Color(0x551F4FA8)) : _ink;
    Sketch.pencilLine(c, game.stroke, p, seed: seed + 101, amplitude: 0.8);
  }
}

/// Basit bilgi yazıları. (Geçici: metinler ileride dil dosyasına taşınacak.)
class Hud extends Component with HasGameReference<InkickGame> {
  final _big = TextPaint(
    style: const TextStyle(
      fontSize: 40,
      fontWeight: FontWeight.w700,
      color: Color(0xFF1F4FA8),
    ),
  );
  final _small = TextPaint(
    style: const TextStyle(fontSize: 16, color: Color(0xFF333333)),
  );

  @override
  void render(Canvas canvas) {
    final s = game.size;
    _small.render(canvas, '${game.goals} / ${game.shots}', Vector2(s.x - 16, 16),
        anchor: Anchor.topRight);

    if (game.phase == Phase.aiming && game.stroke.isEmpty) {
      _small.render(canvas, 'Toptan kaleye bir eğri çiz',
          Vector2(s.x / 2, s.y * 0.9), anchor: Anchor.center);
    }
    final sim = game.sim;
    if (game.phase == Phase.result && sim != null) {
      final text = switch (sim.outcome!) {
        Outcome.goal => sim.topCorner ? 'DOKSAN!' : (sim.offThePost ? 'DİREKTEN GOL!' : 'GOL!'),
        Outcome.saved => 'Kaleci kurtardı',
        Outcome.wall => 'Baraja çarptı',
        Outcome.post => 'Direk!',
        Outcome.miss => 'Dışarı',
      };
      _big.render(canvas, text, Vector2(s.x / 2, s.y * 0.5), anchor: Anchor.center);
    }
  }
}
