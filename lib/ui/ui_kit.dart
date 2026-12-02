import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/sound.dart';
import 'glyphs.dart';
import 'scale.dart';

/// Menü ekranlarının ortak parçaları: renkler, yazı, eğik (yayın grafiği) düğmeler ve kartlar.
/// Dil: koyu zemin, altın vurgu, dar ve eğik yazı (Barlow Condensed), eğik köşeli şekiller,
/// kalın koyu kenar + alt gölge, parlama ve hareket.
const kFont = 'Barlow';

const uiInk = Color(0xFF160B1C);
const uiGold = Color(0xFFFFD23F);
const uiTeal = Color(0xFF14B8A6);
const uiPurple = Color(0xFF3B2A55);
const uiMagenta = Color(0xFFB8336A);
const uiBlue = Color(0xFF2F6FDB);
const uiSoft = Color(0xFFB9C2D8);
const uiRed = Color(0xFFFF8A8A);

/// Yazı: Barlow Condensed dardır, bu yüzden boyutlar 1,12 ile büyütülür.
TextStyle uiText(double size,
        {Color color = const Color(0xFFFFFFFF), FontWeight w = FontWeight.w800, bool italic = false, double spacing = 0, bool shadow = true}) =>
    TextStyle(
      fontFamily: kFont,
      fontSize: size * 1.12,
      fontWeight: w,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color,
      letterSpacing: spacing,
      decoration: TextDecoration.none,
      shadows: shadow ? const [Shadow(blurRadius: 8, color: Color(0xAA000000), offset: Offset(0, 3))] : const [],
    );

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

/// Eğik (paralelkenar) şekil: üst kenar sağa kayık.
Path skewPath(Rect r, double skew) => Path()
  ..moveTo(r.left + skew, r.top)
  ..lineTo(r.right, r.top)
  ..lineTo(r.right - skew, r.bottom)
  ..lineTo(r.left, r.bottom)
  ..close();

/// Eğik gövde çizici: alt gölge, degrade, üst parlama, koyu kenar, isteğe bağlı parıltı ve ışıma.
class SkewPainter extends CustomPainter {
  final Color top, bottom;
  final double skew, depth, shine, glow;
  final bool selected;
  SkewPainter({required this.top, required this.bottom, this.skew = 14, this.depth = 6, this.shine = -1, this.glow = 0, this.selected = false});

  @override
  void paint(Canvas c, Size s) {
    final body = Rect.fromLTWH(0, 0, s.width, s.height - depth);
    final path = skewPath(body, skew);
    if (glow > 0) {
      c.drawPath(path, Paint()
        ..color = top.withValues(alpha: 0.55 * glow)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
    }
    // Alt gölge (derinlik).
    c.drawPath(path.shift(Offset(0, depth)), Paint()..color = _mix(bottom, const Color(0xFF000000), 0.55));
    c.drawPath(path, Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom]).createShader(body));
    c.save();
    c.clipPath(path);
    // Üst yarıda hafif parlama.
    c.drawRect(Rect.fromLTWH(0, 0, s.width, body.height * 0.5), Paint()..color = const Color(0x2EFFFFFF));
    // Alt kenarda ince koyu bant.
    c.drawRect(Rect.fromLTWH(0, body.height - 3, s.width, 3), Paint()..color = const Color(0x26000000));
    if (shine >= 0 && shine <= 1) {
      final x = -s.width * 0.3 + (s.width * 1.6) * shine;
      final band = Path()
        ..moveTo(x, 0)
        ..lineTo(x + 34, 0)
        ..lineTo(x + 34 - 22, body.height)
        ..lineTo(x - 22, body.height)
        ..close();
      c.drawPath(band, Paint()..color = const Color(0x55FFFFFF));
    }
    c.restore();
    c.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..color = uiInk);
    if (selected) {
      c.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFFFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant SkewPainter o) =>
      o.top != top || o.bottom != bottom || o.shine != shine || o.glow != glow || o.selected != selected || o.depth != depth;
}

/// Basılınca küçülen, parıltı ve ışıma animasyonlu eğik düğme.
class SkewButton extends StatefulWidget {
  final String label;
  final String? subtitle;
  final Glyph? glyph;
  final VoidCallback onTap;
  final Color top, bottom, textColor;
  final double height, fontSize;
  final bool animate;
  const SkewButton({
    super.key,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.glyph,
    this.top = uiGold,
    this.bottom = const Color(0xFFFF9F1C),
    this.textColor = uiInk,
    this.height = 64,
    this.fontSize = 28,
    this.animate = false,
  });

  /// Ortak [color]'dan açık/koyu degrade üretir.
  factory SkewButton.color({
    Key? key,
    required String label,
    required VoidCallback onTap,
    required Color color,
    Glyph? glyph,
    String? subtitle,
    Color textColor = const Color(0xFFFFFFFF),
    double height = 52,
    double fontSize = 21,
  }) =>
      SkewButton(
        key: key,
        label: label,
        onTap: onTap,
        glyph: glyph,
        subtitle: subtitle,
        top: _mix(color, const Color(0xFFFFFFFF), 0.22),
        bottom: _mix(color, const Color(0xFF000000), 0.18),
        textColor: textColor,
        height: height,
        fontSize: fontSize,
      );

  @override
  State<SkewButton> createState() => _SkewButtonState();
}

class _SkewButtonState extends State<SkewButton> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  bool _down = false;

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400))..repeat();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Widget _content() {
    final tc = widget.textColor;
    // Satır yüksekliği 1: yazı kutusu şişmesin, düğmenin içine tam otursun.
    final label = Text(widget.label,
        style: uiText(widget.fontSize, color: tc, italic: true, spacing: 1, shadow: false).copyWith(height: 1.0),
        maxLines: 1,
        softWrap: false);
    // Gövde yüksekliği = düğme yüksekliği − alt gölge (6). İçerik sığmazsa küçülür (taşmaz, kaymaz).
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 14, right: 14, top: 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
        if (widget.glyph != null) ...[
          GlyphIcon(widget.glyph!, size: widget.fontSize * 1.2, color: tc == uiInk ? const Color(0xFFFFFFFF) : tc),
          const SizedBox(width: 10),
        ],
        widget.subtitle == null
            ? label
            : Column(mainAxisSize: MainAxisSize.min, children: [
                label,
                const SizedBox(height: 3),
                Text(widget.subtitle!,
                    style: uiText(widget.fontSize * 0.4, color: tc.withValues(alpha: 0.85), w: FontWeight.w700, spacing: 1.6, shadow: false).copyWith(height: 1.0),
                    maxLines: 1),
              ]),
      ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body(double t) {
      final shine = _c == null ? -1.0 : (t < 0.45 ? t / 0.45 : -1.0);
      final glow = _c == null ? 0.0 : 0.55 + 0.45 * math.sin(t * 2 * math.pi);
      return CustomPaint(
        painter: SkewPainter(top: widget.top, bottom: widget.bottom, shine: shine, glow: glow),
        child: Center(child: _content()),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: () {
        Sound.unlock(); // tarayıcı sesi ancak dokunuşla açar
        Sound.play('pling', volume: 0.3);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 90),
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: _c == null ? body(0) : AnimatedBuilder(animation: _c!, builder: (_, __) => body(_c!.value)),
        ),
      ),
    );
  }
}

/// Eski adlı kısa yol: [color]'dan degrade üreten eğik düğme.
class UiButton extends StatelessWidget {
  final String label;
  final Color color;
  final Color textColor;
  final bool big;
  final bool small;
  final VoidCallback onTap;
  final Glyph? glyph;
  const UiButton(
      {super.key,
      required this.label,
      required this.color,
      required this.onTap,
      this.textColor = const Color(0xFFFFFFFF),
      this.big = false,
      this.small = false,
      this.glyph});

  @override
  Widget build(BuildContext context) => SkewButton.color(
        label: label,
        onTap: onTap,
        color: color,
        glyph: glyph,
        textColor: textColor,
        height: big ? 66 : (small ? 48 : 56),
        fontSize: big ? 30 : (small ? 17 : 21),
      );
}

/// Ana menü karosu (eFootball'daki gibi): simge üstte, ad altta, eğik ve renkli.
class MenuTile extends StatefulWidget {
  final String label;
  final String? caption;
  final Glyph glyph;
  final Color color;
  final VoidCallback onTap;
  final double height;
  const MenuTile({super.key, required this.label, required this.glyph, required this.color, required this.onTap, this.caption, this.height = 100});

  @override
  State<MenuTile> createState() => _MenuTileState();
}

class _MenuTileState extends State<MenuTile> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final top = _mix(widget.color, const Color(0xFFFFFFFF), 0.25), bottom = _mix(widget.color, const Color(0xFF000000), 0.25);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: () {
        Sound.unlock(); // tarayıcı sesi ancak dokunuşla açar
        Sound.play('pling', volume: 0.3);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.95 : 1,
        duration: const Duration(milliseconds: 90),
        child: SizedBox(
          height: widget.height,
          child: CustomPaint(
            painter: SkewPainter(top: top, bottom: bottom, skew: 12, depth: 5),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 5, left: 12, right: 12),
              child: Row(children: [
                GlyphIcon(widget.glyph, size: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(widget.label, softWrap: false, style: uiText(19, italic: true, spacing: 0.5), maxLines: 1),
                    ),
                    if (widget.caption != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(widget.caption!, softWrap: false, style: uiText(11, color: const Color(0xCCFFFFFF), w: FontWeight.w700, spacing: 1, shadow: false), maxLines: 1),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Küçük seçilebilir etiket (test menüsünde kat ve şaka seçimi).
class UiChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final double? width;
  const UiChip({super.key, required this.label, required this.onTap, this.selected = false, this.color = uiPurple, this.width});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(
        painter: SkewPainter(
          top: selected ? const Color(0xFFFFE680) : _mix(color, const Color(0xFFFFFFFF), 0.18),
          bottom: selected ? uiGold : _mix(color, const Color(0xFF000000), 0.2),
          skew: 8,
          depth: 3,
        ),
        child: Container(
          width: width,
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 11),
          alignment: width != null ? Alignment.center : null,
          child: Text(label,
              textAlign: TextAlign.center,
              style: uiText(14, color: selected ? uiInk : const Color(0xFFFFFFFF), w: FontWeight.w700, shadow: false, spacing: 0.4)),
        ),
      ),
    );
  }
}

/// Alt sayfa başlığı: eğik altın plaka + ad.
class UiHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  const UiHeader({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Stack(alignment: Alignment.center, children: [
        Text(title,
            style: TextStyle(
              fontFamily: kFont,
              fontSize: 40 * 1.12,
              fontWeight: FontWeight.w800,
              fontStyle: FontStyle.italic,
              letterSpacing: 1,
              decoration: TextDecoration.none,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 8
                ..strokeJoin = StrokeJoin.round
                ..color = uiInk,
            )),
        Text(title, style: uiText(40, color: uiGold, italic: true, spacing: 1, shadow: false)),
      ]),
      const SizedBox(height: 4),
      // Altın çizgi
      SizedBox(
        height: 6,
        width: 150,
        child: CustomPaint(painter: SkewPainter(top: uiGold, bottom: const Color(0xFFFF9F1C), skew: 10, depth: 0)),
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 8),
        Text(subtitle!, textAlign: TextAlign.center, style: uiText(14, color: uiSoft, w: FontWeight.w700, spacing: 0.4)),
      ],
    ]);
  }
}

/// Başlıklı, kaydırılabilir alt sayfa ve altta GERİ düğmesi.
class UiPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback onBack;
  final Widget child;
  const UiPage({super.key, required this.title, this.subtitle, required this.onBack, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 22),
        UiHeader(title: title, subtitle: subtitle),
        const SizedBox(height: 16),
        Expanded(child: SingleChildScrollView(child: child)),
        const SizedBox(height: 12),
        SkewButton.color(label: 'BACK', glyph: Glyph.back, color: uiPurple, onTap: onBack, height: 52),
        const SizedBox(height: 20),
      ],
    );
  }
}

/// Koyu cam kart: sol kenarda renkli şerit.
class UiCard extends StatelessWidget {
  final Widget child;
  final Color border;
  const UiCard({super.key, required this.child, this.border = const Color(0x55FFFFFF)});

  @override
  Widget build(BuildContext context) {
    final accent = border.a > 0.9 ? border : const Color(0xFF6B5A99);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xE61D1236), Color(0xE60F0A22)]),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x33FFFFFF), width: 1),
      ),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 5, decoration: BoxDecoration(color: accent, borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)))),
          Expanded(child: Padding(padding: const EdgeInsets.all(12), child: child)),
        ]),
      ),
    );
  }
}

/// İçeriği 390 px'lik tasarım genişliğinde yerleştirip ekrana oranlar: dar ekranda küçülür,
/// geniş çerçevede büyür. Dokunma da doğru çalışır.
class ScaledBox extends StatelessWidget {
  final Widget child;
  const ScaledBox({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, bc) {
      final k = uiScale(bc.maxWidth);
      return ClipRect(
        child: SizedBox(
          width: bc.maxWidth,
          height: bc.maxHeight,
          child: Transform.scale(
            scale: k,
            alignment: Alignment.topLeft,
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: bc.maxWidth / k,
              maxWidth: bc.maxWidth / k,
              minHeight: bc.maxHeight / k,
              maxHeight: bc.maxHeight / k,
              child: child,
            ),
          ),
        ),
      );
    });
  }
}
