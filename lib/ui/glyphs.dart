import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum Glyph { ball, bolt, help, sound, soundOff, tower, star, book, back, target }

/// Menü simgeleri: yazı tipi ya da resim yok, hepsi kodla çizilir.
class GlyphIcon extends StatelessWidget {
  final Glyph glyph;
  final double size;
  final Color color;
  final Color edge;
  const GlyphIcon(this.glyph, {super.key, this.size = 32, this.color = const Color(0xFFFFFFFF), this.edge = const Color(0xFF160B1C)});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _GlyphPainter(glyph, color, edge)));
}

class _GlyphPainter extends CustomPainter {
  final Glyph g;
  final Color color, edge;
  _GlyphPainter(this.g, this.color, this.edge);

  @override
  void paint(Canvas c, Size s) {
    final u = s.width;
    final fill = Paint()..color = color;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.6, u * 0.07)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = edge;
    Offset p(double x, double y) => Offset(x * u, y * u);

    void poly(List<Offset> pts) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final o in pts.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      path.close();
      c.drawPath(path, fill);
      c.drawPath(path, line);
    }

    switch (g) {
      case Glyph.ball:
        final r = u * 0.46;
        c.drawCircle(p(0.5, 0.5), r, fill);
        // Orta beşgen ve kenara uzanan çizgiler.
        final pent = [
          for (var i = 0; i < 5; i++)
            p(0.5 + 0.2 * math.cos(-math.pi / 2 + i * 2 * math.pi / 5), 0.5 + 0.2 * math.sin(-math.pi / 2 + i * 2 * math.pi / 5))
        ];
        final pp = Path()..addPolygon(pent, true);
        c.drawPath(pp, Paint()..color = edge);
        for (final o in pent) {
          final d = (o - p(0.5, 0.5));
          final e = p(0.5, 0.5) + d / d.distance * r;
          c.drawLine(o, e, line);
        }
        c.drawCircle(p(0.5, 0.5), r, line);
      case Glyph.bolt:
        poly([p(0.62, 0.02), p(0.16, 0.56), p(0.45, 0.56), p(0.34, 0.98), p(0.84, 0.40), p(0.55, 0.40), p(0.74, 0.02)]);
      case Glyph.help:
        c.drawCircle(p(0.5, 0.5), u * 0.46, fill);
        c.drawCircle(p(0.5, 0.5), u * 0.46, line);
        final tp = TextPainter(
          text: TextSpan(text: '?', style: TextStyle(fontFamily: 'Barlow', fontSize: u * 0.78, fontWeight: FontWeight.w800, fontStyle: FontStyle.italic, color: edge)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, Offset((u - tp.width) / 2, (u - tp.height) / 2));
      case Glyph.sound:
      case Glyph.soundOff:
        poly([p(0.08, 0.38), p(0.28, 0.38), p(0.5, 0.18), p(0.5, 0.82), p(0.28, 0.62), p(0.08, 0.62)]);
        if (g == Glyph.sound) {
          for (final rr in [0.16, 0.3]) {
            c.drawArc(Rect.fromCircle(center: p(0.5, 0.5), radius: u * rr + u * 0.1), -0.9, 1.8, false, line..strokeWidth = u * 0.08);
          }
        } else {
          c.drawLine(p(0.66, 0.34), p(0.94, 0.66), Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = u * 0.1
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFFFF5A5A));
          c.drawLine(p(0.94, 0.34), p(0.66, 0.66), Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = u * 0.1
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFFFF5A5A));
        }
      case Glyph.tower:
        // Üç kat: aşağıdan yukarıya daralan bloklar.
        for (var i = 0; i < 3; i++) {
          final w = 0.84 - i * 0.2;
          final y = 0.7 - i * 0.28;
          final r = Rect.fromLTWH(u * (0.5 - w / 2), u * y, u * w, u * 0.25);
          c.drawRect(r, fill);
          c.drawRect(r, line);
        }
        poly([p(0.42, 0.14), p(0.5, 0.0), p(0.58, 0.14)]);
      case Glyph.star:
        final pts = <Offset>[];
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5;
          final r = i.isEven ? 0.48 : 0.2;
          pts.add(p(0.5 + r * math.cos(a), 0.52 + r * math.sin(a)));
        }
        poly(pts);
      case Glyph.book:
        poly([p(0.06, 0.2), p(0.48, 0.28), p(0.48, 0.88), p(0.06, 0.8)]);
        poly([p(0.94, 0.2), p(0.52, 0.28), p(0.52, 0.88), p(0.94, 0.8)]);
      case Glyph.back:
        poly([p(0.62, 0.15), p(0.2, 0.5), p(0.62, 0.85), p(0.62, 0.65), p(0.9, 0.65), p(0.9, 0.35), p(0.62, 0.35)]);
      case Glyph.target:
        // Hedef tahtası: iç içe üç daire.
        c.drawCircle(p(0.5, 0.5), u * 0.42, fill);
        c.drawCircle(p(0.5, 0.5), u * 0.42, line);
        c.drawCircle(p(0.5, 0.5), u * 0.24, line);
        c.drawCircle(p(0.5, 0.5), u * 0.07, line);
    }
  }

  @override
  bool shouldRepaint(covariant _GlyphPainter old) => old.g != g || old.color != color || old.edge != edge;
}
