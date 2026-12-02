import 'dart:math' as math;

import '../ui/scale.dart';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/painting.dart' show TextStyle, FontWeight, FontStyle, Shadow;

import 'inkick_game.dart';
import 'scoring.dart';

/// Golden sonra alttan kayarak gelen coşku bandı:
/// seri adı, puan dökümü, toplam ve dolan "Tribün Coşkusu" çubuğu.
class HypeBanner extends Component with HasGameReference<InkickGame> {
  static const duration = 3.1;

  ShotReport? _report;
  double _t = 0;
  double _hypeFrom = 0, _hypeTo = 0;

  void show(ShotReport report, {required double hypeFrom, required double hypeTo}) {
    _report = report;
    _t = 0;
    _hypeFrom = hypeFrom;
    _hypeTo = hypeTo;
  }

  void hide() => _report = null;

  @override
  void update(double dt) {
    if (_report == null) return;
    _t += dt;
    if (_t > duration) _report = null;
  }

  static Color tierColor(int streak) => switch (streak) {
        <= 1 => const Color(0xFF50DCFF),
        2 => const Color(0xFF7CFC6B),
        3 => const Color(0xFFFFD23F),
        4 => const Color(0xFFFF8A3D),
        _ => const Color(0xFFFF4DD2),
      };

  static TextPaint _text(double size, Color color,
          {FontWeight weight = FontWeight.w700, bool italic = false, double spacing = 0}) =>
      TextPaint(
        style: TextStyle(fontFamily: 'Barlow', 
          fontSize: size,
          fontWeight: weight,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          color: color,
          letterSpacing: spacing,
          shadows: const [Shadow(blurRadius: 6, color: Color(0x99000000), offset: Offset(0, 2))],
        ),
      );

  double _ease(double x) => 1 - math.pow(1 - x.clamp(0.0, 1.0), 3).toDouble();

  @override
  void render(Canvas canvas) {
    if (_report == null) return;
    // Tasarım 390 px genişlik içindir; dar/geniş ekrana oranlanır.
    final k = uiScale(game.size.x);
    canvas.save();
    canvas.scale(k);
    _draw(canvas, game.size / k);
    canvas.restore();
  }

  void _draw(Canvas canvas, Vector2 s) {
    final r = _report;
    if (r == null) return;
    final accent = tierColor(r.streak);

    // Giriş: alttan kayar. Çıkış: solar.
    final enter = _ease(_t / 0.3);
    final fade = _t > duration - 0.35 ? (duration - _t) / 0.35 : 1.0;
    final lines = r.items.length + (r.multiplier > 1 ? 1 : 0);
    final panelH = 128.0 + lines * 22;
    final panelW = math.min(s.x - 28, 380.0);
    final left = (s.x - panelW) / 2;
    final top = s.y - panelH - 26 + (1 - enter) * (panelH + 40);

    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, fade.clamp(0.0, 1.0)));

    // Eğik (paralelkenar) panel.
    const skew = 14.0;
    final panel = Path()
      ..moveTo(left + skew, top)
      ..lineTo(left + panelW, top)
      ..lineTo(left + panelW - skew, top + panelH)
      ..lineTo(left, top + panelH)
      ..close();
    canvas.drawPath(
      panel,
      Paint()
        ..shader = Gradient.linear(
          Offset(left, top),
          Offset(left + panelW, top + panelH),
          [const Color(0xE60B1A33), const Color(0xE62A1050)],
        ),
    );
    canvas.drawPath(panel, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = accent.withValues(alpha: 0.9)
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 3));
    // Sol renk şeridi.
    canvas.drawPath(
      Path()
        ..moveTo(left + skew, top)
        ..lineTo(left + skew + 8, top)
        ..lineTo(left + 8, top + panelH)
        ..lineTo(left, top + panelH)
        ..close(),
      Paint()..color = accent,
    );

    final x0 = left + 26, x1 = left + panelW - 22;

    // Başlık: seri adı + yıldızlar. Hafifçe büyüyerek gelir.
    final starCount = math.min(r.streak, 5);
    final pop = _t < 0.45 ? 1 + 0.25 * math.sin(_t / 0.45 * math.pi) : 1.0;
    final title = _text(32, accent, weight: FontWeight.w900, italic: true, spacing: 1);
    // Uzun seri adları yıldızlara taşmasın: gerekirse küçült.
    final room = (x1 - 22.0 * starCount - 8) - x0;
    final width = title.getLineMetrics(r.tier).width;
    final fit = width > room ? room / width : 1.0;
    canvas.save();
    canvas.translate(x0, top + 28);
    canvas.scale(fit * pop);
    title.render(canvas, r.tier, Vector2.zero(), anchor: Anchor.centerLeft);
    canvas.restore();
    for (var i = 0; i < starCount; i++) {
      _star(canvas, Offset(x1 - 10 - i * 22, top + 28), 9, accent);
    }

    // Döküm satırları sırayla belirir.
    var y = top + 62.0;
    final label = _text(17, const Color(0xFFE8ECF5), weight: FontWeight.w600);
    final pts = _text(17, const Color(0xFFFFD23F), weight: FontWeight.w800);
    for (var i = 0; i < r.items.length; i++) {
      final appear = ((_t - 0.25 - i * 0.14) / 0.15).clamp(0.0, 1.0);
      if (appear > 0) {
        final dx = (1 - appear) * 30;
        label.render(canvas, r.items[i].label, Vector2(x0 + dx, y), anchor: Anchor.centerLeft);
        pts.render(canvas, '+${r.items[i].points}', Vector2(x1 + dx, y), anchor: Anchor.centerRight);
      }
      y += 22;
    }
    if (r.multiplier > 1) {
      final appear = ((_t - 0.25 - r.items.length * 0.14) / 0.15).clamp(0.0, 1.0);
      if (appear > 0) {
        _text(17, accent, weight: FontWeight.w800)
            .render(canvas, 'STREAK', Vector2(x0, y), anchor: Anchor.centerLeft);
        _text(17, accent, weight: FontWeight.w900)
            .render(canvas, '×${_fmt(r.multiplier)}', Vector2(x1, y), anchor: Anchor.centerRight);
      }
      y += 22;
    }

    // Toplam: sayarak artar.
    final countT = ((_t - 0.3 - lines * 0.14) / 0.4).clamp(0.0, 1.0);
    final shown = (r.total * _ease(countT)).round();
    _text(15, const Color(0xFFB9C2D8), weight: FontWeight.w700, spacing: 1.5)
        .render(canvas, 'TOTAL', Vector2(x0, y + 4), anchor: Anchor.centerLeft);
    _text(27, const Color(0xFFFFFFFF), weight: FontWeight.w900)
        .render(canvas, '+$shown', Vector2(x1, y + 4), anchor: Anchor.centerRight);

    // Tribün coşkusu çubuğu.
    final barY = top + panelH - 22;
    final barL = x0 - 4, barR = x1;
    final fillT = _ease(((_t - 0.6) / 0.8));
    final value = _hypeFrom + (_hypeTo - _hypeFrom) * fillT;
    final full = value >= 0.999;
    _text(13, const Color(0xFFB9C2D8), weight: FontWeight.w800, spacing: 1.5).render(
        canvas, full ? 'THE CROWD GOES WILD!' : 'CROWD HYPE', Vector2(barL, barY - 12),
        anchor: Anchor.centerLeft);
    final track = RRect.fromLTRBR(barL, barY - 4, barR, barY + 6, const Radius.circular(5));
    canvas.drawRRect(track, Paint()..color = const Color(0x55FFFFFF));
    if (value > 0) {
      final fill = RRect.fromLTRBR(
          barL, barY - 4, barL + (barR - barL) * value.clamp(0.0, 1.0), barY + 6, const Radius.circular(5));
      final glow = full ? 0.6 + 0.4 * math.sin(_t * 14) : 0.0;
      canvas.drawRRect(
        fill,
        Paint()
          ..shader = Gradient.linear(
            Offset(barL, 0),
            Offset(barR, 0),
            [const Color(0xFFFFE14D), const Color(0xFFFF8A3D), const Color(0xFFFF3D6E)],
            const [0, 0.5, 1],
          ),
      );
      if (full) {
        canvas.drawRRect(fill, Paint()
          ..color = Color.fromRGBO(255, 230, 120, 0.5 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      }
    }
    canvas.restore();
  }

  void _star(Canvas c, Offset center, double r, Color color) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * 0.45;
      final pt = center + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    c.drawPath(p..close(), Paint()..color = color);
  }

  static String _fmt(double m) => m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(1);
}
