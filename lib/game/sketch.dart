import 'dart:math' as math;
import 'dart:ui';

/// Elle çizilmiş görünüm için yardımcılar. Saf Dart: test edilebilir.
///
/// "Kaynayan çizgi": aynı çizgi her karede değil, birkaç karede bir
/// farklı bir tohumla hafifçe titretilir.
class Sketch {
  Sketch._();

  /// [points] dizisinin her noktasını [amplitude] piksel içinde,
  /// [seed]'e bağlı olarak (her seferinde aynı sonuç) kaydırır.
  static List<Offset> wobble(
    List<Offset> points, {
    required int seed,
    double amplitude = 1.2,
  }) {
    final rnd = math.Random(seed);
    return [
      for (final p in points)
        p.translate(
          (rnd.nextDouble() * 2 - 1) * amplitude,
          (rnd.nextDouble() * 2 - 1) * amplitude,
        ),
    ];
  }

  /// İki nokta arasındaki düz çizgiyi [step] piksel aralıklı noktalara böler.
  static List<Offset> subdivide(Offset a, Offset b, {double step = 10}) {
    final length = (b - a).distance;
    final n = math.max(1, (length / step).ceil());
    return [for (var i = 0; i <= n; i++) Offset.lerp(a, b, i / n)!];
  }

  /// Noktalardan yumuşak bir yol (ardışık orta noktalardan geçen eğri).
  static Path smoothPath(List<Offset> pts) {
    final path = Path();
    if (pts.isEmpty) return path;
    path.moveTo(pts.first.dx, pts.first.dy);
    if (pts.length < 3) {
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      return path;
    }
    for (var i = 1; i < pts.length - 1; i++) {
      final mid = Offset(
        (pts[i].dx + pts[i + 1].dx) / 2,
        (pts[i].dy + pts[i + 1].dy) / 2,
      );
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  /// Kalemle çizilmiş bir çizgi: iki ince, hafif farklı titreşimli geçiş.
  static void pencilLine(
    Canvas canvas,
    List<Offset> pts,
    Paint paint, {
    required int seed,
    double amplitude = 1.2,
  }) {
    canvas.drawPath(
      smoothPath(wobble(pts, seed: seed, amplitude: amplitude)),
      paint,
    );
    final second = Paint()
      ..color = paint.color.withValues(alpha: paint.color.a * 0.45)
      ..strokeWidth = paint.strokeWidth * 0.7
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      smoothPath(wobble(pts, seed: seed + 7919, amplitude: amplitude)),
      second,
    );
  }
}
