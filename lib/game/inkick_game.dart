import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';

import 'sketch.dart';

/// İlk iskelet sahnesi: kareli kâğıt, kale, top ve parmakla çizilen eğri.
/// Fizik ve atış bir sonraki adımda eklenecek.
class InkickGame extends FlameGame {
  /// Kaynayan çizgi tohumu; saniyede ~8 kez değişir.
  int boilSeed = 0;
  double _boilTimer = 0;

  @override
  Color backgroundColor() => const Color(0xFFF7F3E8);

  @override
  Future<void> onLoad() async {
    add(PaperBackground());
    add(GoalSketch());
    add(BallSketch());
    add(DrawLayer());
  }

  @override
  void update(double dt) {
    super.update(dt);
    _boilTimer += dt;
    if (_boilTimer > 0.12) {
      _boilTimer = 0;
      boilSeed++;
    }
  }
}

/// Kareli matematik defteri kâğıdı.
class PaperBackground extends Component with HasGameReference<InkickGame> {
  static const _cell = 24.0;
  final _grid = Paint()
    ..color = const Color(0x553A7BD5)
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

/// Kurşun kalemle çizilmiş kale (hafif perspektifli).
class GoalSketch extends Component with HasGameReference<InkickGame> {
  final _pencil = Paint()
    ..color = const Color(0xFF3B3B3B)
    ..strokeWidth = 2.4
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _net = Paint()
    ..color = const Color(0x553B3B3B)
    ..strokeWidth = 1
    ..style = PaintingStyle.stroke;

  @override
  void render(Canvas canvas) {
    final s = game.size;
    final w = s.x * 0.62;
    final h = w * 0.33;
    final left = (s.x - w) / 2;
    final top = s.y * 0.16;
    final bl = Offset(left, top + h);
    final tl = Offset(left, top);
    final tr = Offset(left + w, top);
    final br = Offset(left + w, top + h);

    // File: ince çapraz çizgiler.
    for (var x = left; x <= left + w; x += 14) {
      canvas.drawLine(Offset(x, top), Offset(x, top + h), _net);
    }
    for (var y = top; y <= top + h; y += 14) {
      canvas.drawLine(Offset(left, y), Offset(left + w, y), _net);
    }

    final seed = game.boilSeed;
    Sketch.pencilLine(canvas, Sketch.subdivide(bl, tl), _pencil, seed: seed);
    Sketch.pencilLine(canvas, Sketch.subdivide(tl, tr), _pencil, seed: seed + 1);
    Sketch.pencilLine(canvas, Sketch.subdivide(tr, br), _pencil, seed: seed + 2);
    // Kale çizgisi.
    Sketch.pencilLine(
      canvas,
      Sketch.subdivide(Offset(0, top + h), Offset(s.x, top + h)),
      _net..strokeWidth = 1.4,
      seed: seed + 3,
    );
  }
}

/// Top: kendi desenimiz (yıldız), hiçbir markanın topuna benzemez.
class BallSketch extends Component with HasGameReference<InkickGame> {
  final _ink = Paint()
    ..color = const Color(0xFF2B2B2B)
    ..strokeWidth = 2.2
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _fill = Paint()..color = const Color(0xFFFFFFFF);
  final _shadow = Paint()..color = const Color(0x33000000);

  Offset get center => Offset(game.size.x / 2, game.size.y * 0.82);
  double get radius => game.size.x * 0.045;

  @override
  void render(Canvas canvas) {
    final c = center;
    final r = radius;
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(0, r * 0.9), width: r * 2, height: r * 0.6),
      _shadow,
    );
    canvas.drawCircle(c, r, _fill);
    final ring = [
      for (var i = 0; i <= 24; i++)
        c + Offset.fromDirection(i / 24 * 6.2832, r),
    ];
    Sketch.pencilLine(canvas, ring, _ink, seed: game.boilSeed + 11, amplitude: 0.7);
    // Beş köşeli yıldız deseni.
    final star = [
      for (var i = 0; i <= 5; i++)
        c + Offset.fromDirection(-1.5708 + i * 2 * 6.2832 / 5, r * 0.55),
    ];
    Sketch.pencilLine(canvas, star, _ink..strokeWidth = 1.6,
        seed: game.boilSeed + 13, amplitude: 0.5);
    _ink.strokeWidth = 2.2;
  }
}

/// Parmakla çizilen eğri. Şimdilik yalnızca çizer; atış sonraki adımda.
class DrawLayer extends PositionComponent
    with DragCallbacks, HasGameReference<InkickGame> {
  final List<Offset> _points = [];
  final _stroke = Paint()
    ..color = const Color(0xFF1F4FA8)
    ..strokeWidth = 3.2
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    this.size = size;
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    _points
      ..clear()
      ..add(event.localPosition.toOffset());
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    final p = event.localEndPosition.toOffset();
    if (_points.isEmpty || (p - _points.last).distance > 4) {
      _points.add(p);
    }
  }

  @override
  void render(Canvas canvas) {
    if (_points.length < 2) return;
    Sketch.pencilLine(canvas, _points, _stroke,
        seed: game.boilSeed + 101, amplitude: 0.8);
  }
}
