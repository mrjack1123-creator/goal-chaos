import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'glyphs.dart';
import 'ui_kit.dart';

/// Menü arka planı: oyun sahnesinin üstüne koyu degrade, yavaş kayan renkli ışık bantları ve
/// yanıp sönen parıltılar. Yayın grafiği havası verir.
class MenuBackdrop extends StatefulWidget {
  const MenuBackdrop({super.key});

  @override
  State<MenuBackdrop> createState() => _MenuBackdropState();
}

class _MenuBackdropState extends State<MenuBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 24))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _BackdropPainter(_c.value), size: Size.infinite)),
      );
}

class _BackdropPainter extends CustomPainter {
  final double t;
  _BackdropPainter(this.t);

  static final _sparks = () {
    final r = math.Random(7);
    return [for (var i = 0; i < 26; i++) (r.nextDouble(), r.nextDouble(), r.nextDouble() * 6.28, 1 + r.nextDouble() * 2.2)];
  }();

  @override
  void paint(Canvas c, Size s) {
    final full = Rect.fromLTWH(0, 0, s.width, s.height);
    // Koyu degrade: üst ve alt koyu, ortada sahne görünür.
    c.drawRect(
        full,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xD90A0518), Color(0x660A0518), Color(0x330A0518), Color(0xB80A0518), Color(0xF20A0518)],
            stops: [0, 0.28, 0.5, 0.68, 1],
          ).createShader(full));
    // Kayan eğik ışık bantları.
    void band(double phase, double w, Color color) {
      final x = ((t + phase) % 1.0) * (s.width + 400) - 200;
      final p = Path()
        ..moveTo(x, 0)
        ..lineTo(x + w, 0)
        ..lineTo(x + w - s.height * 0.45, s.height)
        ..lineTo(x - s.height * 0.45, s.height)
        ..close();
      c.drawPath(p, Paint()..color = color);
    }

    band(0.05, 70, const Color(0x18FFD23F));
    band(0.38, 120, const Color(0x14B8336A));
    band(0.7, 50, const Color(0x1614B8A6));
    // Parıltılar.
    for (final (x, y, ph, r) in _sparks) {
      final a = 0.25 + 0.35 * (0.5 + 0.5 * math.sin(t * 2 * math.pi * 3 + ph));
      c.drawCircle(Offset(x * s.width, y * s.height), r, Paint()..color = Color.fromRGBO(255, 235, 170, a));
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter o) => o.t != t;
}

/// INKICK yazısı: degrade dolgulu, kalın kenarlı, gölgeli; arkasında topun çizdiği ışıklı eğri.
class InkickLogo extends StatefulWidget {
  final double width;
  const InkickLogo({super.key, this.width = 320});

  @override
  State<InkickLogo> createState() => _InkickLogoState();
}

class _InkickLogoState extends State<InkickLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width;
    final fs = w * 0.27;
    TextStyle base(Paint? fg, Color? col) => TextStyle(
          fontFamily: kFont,
          fontSize: fs,
          fontWeight: FontWeight.w800,
          fontStyle: FontStyle.italic,
          letterSpacing: 3,
          height: 1,
          decoration: TextDecoration.none,
          foreground: fg,
          color: col,
        );
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = fs * 0.16
      ..strokeJoin = StrokeJoin.round
      ..color = uiInk;
    final fill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF6C2), Color(0xFFFFD23F), Color(0xFFFF9F1C)],
        stops: [0, 0.5, 1],
      ).createShader(Rect.fromLTWH(0, 0, w, fs));
    return SizedBox(
      width: w,
      height: fs * 2.05,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        // Işıklı eğri
        Positioned.fill(
          child: AnimatedBuilder(
              animation: _c, builder: (_, __) => CustomPaint(painter: _TrailPainter(Curves.easeOutCubic.transform((_c.value * 1.6).clamp(0.0, 1.0))))),
        ),
        // Gölge ve kalın kenar
        // İki satır: GOAL üstte, CHAOS altta; her biri sığmazsa küçülür.
        SizedBox(
          width: w,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final word in const ['GOAL', 'CHAOS'])
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Stack(children: [
                  Transform.translate(
                      offset: Offset(0, fs * 0.07),
                      child: Text(word, softWrap: false, maxLines: 1, style: base(Paint()..color = const Color(0xFF7A3F00), null))),
                  Text(word, softWrap: false, maxLines: 1, style: base(outline, null)),
                  Text(word, softWrap: false, maxLines: 1, style: base(fill, null)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _TrailPainter extends CustomPainter {
  final double p; // 0..1 çizilme
  _TrailPainter(this.p);

  @override
  void paint(Canvas c, Size s) {
    final path = Path()
      ..moveTo(-s.width * 0.02, s.height * 0.95)
      ..cubicTo(s.width * 0.25, s.height * 0.1, s.width * 0.7, -s.height * 0.35, s.width * 1.02, s.height * 0.1);
    final m = path.computeMetrics().first;
    final part = m.extractPath(0, m.length * p);
    c.drawPath(part, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x6650DCFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    c.drawPath(part, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(colors: [Color(0x0050DCFF), Color(0xFF9BE8FF), Color(0xFFFFFFFF)]).createShader(Offset.zero & s));
    if (p > 0.02) {
      final tan = m.getTangentForOffset(m.length * p)!;
      final r = 11.0;
      c.save();
      c.translate(tan.position.dx, tan.position.dy);
      final ball = Paint()..color = const Color(0xFFFFFFFF);
      c.drawCircle(Offset.zero, r, ball);
      c.drawCircle(Offset.zero, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = uiInk);
      final pent = Path();
      for (var i = 0; i < 5; i++) {
        final a = -math.pi / 2 + i * 2 * math.pi / 5;
        final pt = Offset(math.cos(a), math.sin(a)) * (r * 0.42);
        i == 0 ? pent.moveTo(pt.dx, pt.dy) : pent.lineTo(pt.dx, pt.dy);
      }
      pent.close();
      c.drawPath(pent, Paint()..color = uiInk);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _TrailPainter o) => o.p != p;
}

/// "TROL KULESİ" etiketi: eğik kırmızı plaka.
class ModeTag extends StatelessWidget {
  final String text;
  const ModeTag(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: CustomPaint(
        painter: SkewPainter(top: const Color(0xFFFF5A5A), bottom: const Color(0xFFC21F3A), skew: 12, depth: 4),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 4),
          child: Center(
            widthFactor: 1,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const GlyphIcon(Glyph.bolt, size: 16, color: uiGold),
              const SizedBox(width: 6),
              Text(text, style: uiText(14, italic: true, spacing: 3, shadow: false)),
            ]),
          ),
        ),
      ),
    );
  }
}
