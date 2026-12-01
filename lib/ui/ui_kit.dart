import 'package:flutter/widgets.dart';

/// Menü ekranlarının ortak parçaları: renkler, yazı stili, düğme, sayfa çerçevesi.
const uiInk = Color(0xFF160B1C);
const uiGold = Color(0xFFFFD23F);
const uiTeal = Color(0xFF14B8A6);
const uiPurple = Color(0xFF3B2A55);
const uiSoft = Color(0xFFB9C2D8);
const uiRed = Color(0xFFFF8A8A);

TextStyle uiText(double size,
        {Color color = const Color(0xFFFFFFFF), FontWeight w = FontWeight.w800, bool italic = false, double spacing = 0}) =>
    TextStyle(
      fontSize: size,
      fontWeight: w,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color,
      letterSpacing: spacing,
      decoration: TextDecoration.none,
      shadows: const [Shadow(blurRadius: 8, color: Color(0xAA000000), offset: Offset(0, 3))],
    );

/// Kalın kenarlı, gölgeli büyük düğme.
class UiButton extends StatelessWidget {
  final String label;
  final Color color;
  final Color textColor;
  final bool big;
  final bool small;
  final VoidCallback onTap;
  const UiButton(
      {super.key,
      required this.label,
      required this.color,
      required this.onTap,
      this.textColor = const Color(0xFFFFFFFF),
      this.big = false,
      this.small = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: big ? 64 : (small ? 46 : 52),
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: uiInk, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 5), blurRadius: 0)],
        ),
        child: Text(label,
            textAlign: TextAlign.center,
            style: uiText(big ? 26 : (small ? 14 : 18), color: textColor, w: FontWeight.w900, italic: true, spacing: 1.2)
                .copyWith(shadows: const [])),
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
  const UiChip(
      {super.key, required this.label, required this.onTap, this.selected = false, this.color = uiPurple, this.width});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        alignment: width != null ? Alignment.center : null,
        decoration: BoxDecoration(
          color: selected ? uiGold : color,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: uiInk, width: 2),
        ),
        child: Text(label,
            textAlign: TextAlign.center,
            style: uiText(13, color: selected ? uiInk : const Color(0xFFFFFFFF), w: FontWeight.w900).copyWith(shadows: const [])),
      ),
    );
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
        const SizedBox(height: 24),
        Text(title, style: uiText(32, color: uiGold, w: FontWeight.w900, italic: true)),
        if (subtitle != null) Text(subtitle!, textAlign: TextAlign.center, style: uiText(13, color: uiSoft)),
        const SizedBox(height: 16),
        Expanded(child: SingleChildScrollView(child: child)),
        const SizedBox(height: 12),
        UiButton(label: 'GERİ', color: uiPurple, onTap: onBack),
        const SizedBox(height: 20),
      ],
    );
  }
}

/// Yarı saydam koyu kart.
class UiCard extends StatelessWidget {
  final Widget child;
  final Color border;
  const UiCard({super.key, required this.child, this.border = const Color(0x55FFFFFF)});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xCC1A1030),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 1.5),
      ),
      child: child,
    );
  }
}
