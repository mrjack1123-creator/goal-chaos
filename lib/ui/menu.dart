import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/inkick_game.dart';
import '../game/scene3d.dart';
import '../game/sound.dart';
import '../physics/vec3.dart';
import 'admin_menu.dart';
import 'info_pages.dart';
import 'ui_kit.dart';

enum _Page { home, balls, howTo, guide, credits, admin }

/// Ana menü: oyna, toplar, trol rehberi, nasıl oynanır, ses, emeği geçenler, test menüsü.
/// Sahne arkada yaşamaya devam eder.
class MainMenu extends StatefulWidget {
  final InkickGame game;
  const MainMenu({super.key, required this.game});

  @override
  State<MainMenu> createState() => _MainMenuState();
}

class _MainMenuState extends State<MainMenu> {
  _Page _page = _Page.home;

  InkickGame get g => widget.game;

  void _go(_Page p) => setState(() => _page = p);
  void _home() => setState(() => _page = _Page.home);

  @override
  Widget build(BuildContext context) {
    final body = switch (_page) {
      _Page.home => _homePage(),
      _Page.balls => _ballPicker(),
      _Page.howTo => HowToPage(onBack: _home),
      _Page.guide => GuidePage(game: g, onBack: _home),
      _Page.credits => CreditsPage(onBack: _home),
      _Page.admin => AdminPage(game: g, onBack: _home),
    };
    return Container(
      color: const Color(0xB30B0618),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: SafeArea(child: body),
    );
  }

  Widget _stat(String label, String value) => Expanded(
        child: Column(children: [
          Text(value, style: uiText(22, color: uiGold, w: FontWeight.w900, italic: true)),
          Text(label, style: uiText(11, color: uiSoft, spacing: 1.2)),
        ]),
      );

  Widget _link(String label, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Text(label, style: uiText(12, color: uiSoft, spacing: 1.2, w: FontWeight.w700)),
        ),
      );

  Widget _homePage() {
    final inProgress = g.shots > 0;
    return Column(
      children: [
        const Spacer(flex: 2),
        // Başlık: mürekkep kenarlı, eğik.
        Stack(children: [
          Text('INKICK',
              style: TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                letterSpacing: 2,
                decoration: TextDecoration.none,
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 8
                  ..strokeJoin = StrokeJoin.round
                  ..color = uiInk,
              )),
          Text('INKICK', style: uiText(64, color: uiGold, w: FontWeight.w900, italic: true, spacing: 2)),
        ]),
        Text('ÇİZ · FALSO VER · GOL!', style: uiText(14, spacing: 3, color: uiSoft)),
        if (g.testMode)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('TEST MODU · KAT ${g.floor}', style: uiText(12, color: uiRed, spacing: 2)),
          ),
        const Spacer(flex: 2),
        UiButton(label: inProgress ? 'DEVAM ET' : 'OYNA', color: uiGold, textColor: uiInk, big: true, onTap: g.closeMenu),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: UiButton(label: 'TOPLAR', color: uiTeal, small: true, onTap: () => _go(_Page.balls))),
          const SizedBox(width: 12),
          Expanded(child: UiButton(label: 'TROL REHBERİ', color: const Color(0xFF8E2A5B), small: true, onTap: () => _go(_Page.guide))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: UiButton(label: 'NASIL OYNANIR', color: uiPurple, small: true, onTap: () => _go(_Page.howTo))),
          const SizedBox(width: 12),
          Expanded(
            child: UiButton(
              label: Sound.muted ? 'SES: KAPALI' : 'SES: AÇIK',
              color: uiPurple,
              small: true,
              onTap: () {
                Sound.setMuted(!Sound.muted);
                g.saveProgress();
                setState(() {});
              },
            ),
          ),
        ]),
        const Spacer(),
        Row(children: [
          _stat('REKOR KAT', '${g.bestFloor}'),
          _stat('EN İYİ SKOR', '${g.bestScore}'),
          _stat('TOPLAM GOL', '${g.totalGoals}'),
        ]),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _link('EMEĞİ GEÇENLER', () => _go(_Page.credits)),
          Text('·', style: uiText(12, color: uiSoft)),
          _link('TEST MENÜSÜ', () => _go(_Page.admin)),
        ]),
        Text('v1.0.0', style: uiText(11, color: const Color(0xAAB9C2D8), spacing: 1)),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _ballPicker() {
    return Column(
      children: [
        const SizedBox(height: 28),
        Text('TOPLAR', style: uiText(34, color: uiGold, w: FontWeight.w900, italic: true)),
        Text('Gol attıkça yeni toplar açılır', style: uiText(13, color: uiSoft)),
        const SizedBox(height: 22),
        Expanded(
          child: GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.95,
            children: [
              for (var i = 0; i < BallDesign.all.length; i++) _ballCard(i),
            ],
          ),
        ),
        UiButton(label: 'GERİ', color: uiPurple, onTap: _home),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _ballCard(int i) {
    final d = BallDesign.all[i];
    final open = g.ballUnlocked(i);
    final selected = g.ballDesign == i;
    return GestureDetector(
      onTap: open ? () => setState(() => g.selectBall(i)) : null,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xCC1A1030),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? uiGold : const Color(0x55FFFFFF), width: selected ? 3 : 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Opacity(
              opacity: open ? 1 : 0.3,
              child: SizedBox(width: 76, height: 76, child: CustomPaint(painter: _BallPainter(d))),
            ),
            const SizedBox(height: 10),
            Text(d.name.toUpperCase(), style: uiText(14, spacing: 1)),
            Text(open ? (selected ? 'SEÇİLİ' : 'SEÇ') : '${d.unlockGoals} GOL',
                style: uiText(11, color: open ? (selected ? uiGold : uiSoft) : uiRed)),
          ],
        ),
      ),
    );
  }
}

/// Oyun sırasında sağ üstün altında küçük menü düğmesi.
class PauseButton extends StatelessWidget {
  final InkickGame game;
  const PauseButton({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: GestureDetector(
            onTap: game.openMenu,
            child: Container(
              width: 40,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xAA0B1A33),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0x55FFFFFF), width: 1.5),
              ),
              alignment: Alignment.center,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 4, height: 14, color: const Color(0xFFFFFFFF)),
                const SizedBox(width: 5),
                Container(width: 4, height: 14, color: const Color(0xFFFFFFFF)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Top önizlemesi: topun desenini bir kürenin üstüne ışıkla boyar.
class _BallPainter extends CustomPainter {
  final BallDesign design;
  _BallPainter(this.design);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    const n = 64;
    final cell = size.width / n;
    final p = Paint();
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final x = (i + 0.5) / n * 2 - 1, y = (j + 0.5) / n * 2 - 1;
        final rr = x * x + y * y;
        if (rr > 1) continue;
        final z = -math.sqrt(1 - rr);
        final col = design.paint(Vec3(x, -y, z));
        // Basit ışık: sol üstten.
        final light = (0.55 + 0.45 * (-x * 0.5 + -y * 0.6 - z * 0.6)).clamp(0.35, 1.15);
        p.color = Color.fromARGB(
          255,
          (col.r * 255 * light).clamp(0, 255).round(),
          (col.g * 255 * light).clamp(0, 255).round(),
          (col.b * 255 * light).clamp(0, 255).round(),
        );
        canvas.drawRect(Rect.fromLTWH(i * cell, j * cell, cell + 0.6, cell + 0.6), p);
      }
    }
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = uiInk);
    canvas.drawCircle(c.translate(-r * 0.35, -r * 0.4), r * 0.16, Paint()..color = const Color(0x88FFFFFF));
  }

  @override
  bool shouldRepaint(covariant _BallPainter old) => old.design != design;
}
