import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/widgets.dart';

import '../game/inkick_game.dart';
import '../game/scene3d.dart';
import '../game/sound.dart';
import '../physics/vec3.dart';
import '../game/achievements.dart';
import '../physics/tower.dart';
import 'admin_menu.dart';
import 'glyphs.dart';
import 'info_pages.dart';
import 'menu_art.dart';
import 'ui_kit.dart';

enum _Page { home, balls, howTo, guide, credits, admin, profile }

/// Ana menü: yayın grafiği havasında. Üstte istatistikler, ortada logo, altta büyük OYNA düğmesi
/// ve renkli karolar. Sahne arkada yaşamaya devam eder.
class MainMenu extends StatefulWidget {
  final InkickGame game;
  const MainMenu({super.key, required this.game});

  @override
  State<MainMenu> createState() => _MainMenuState();
}

class _MainMenuState extends State<MainMenu> with SingleTickerProviderStateMixin {
  _Page _page = _Page.home;
  late AnimationController _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();

  InkickGame get g => widget.game;

  void _go(_Page p) => setState(() => _page = p);
  void _home() {
    setState(() => _page = _Page.home);
    _enter.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    g.menuPageRequest.addListener(_onPageRequest);
  }

  /// Ekran turu menü sayfasını değiştirir.
  void _onPageRequest() {
    final name = g.menuPageRequest.value;
    if (name == null) return;
    final page = _Page.values.where((p) => p.name == name);
    if (page.isEmpty) return;
    if (page.first == _Page.home) {
      _home();
    } else {
      _go(page.first);
    }
  }

  @override
  void dispose() {
    g.menuPageRequest.removeListener(_onPageRequest);
    _enter.dispose();
    super.dispose();
  }

  /// Sırayla kayarak gelen öğe ([i]: sıra).
  Widget _in(int i, Widget child) {
    final start = (0.08 * i).clamp(0.0, 0.6);
    final anim = CurvedAnimation(parent: _enter, curve: Interval(start, math.min(1.0, start + 0.45), curve: Curves.easeOutCubic));
    return AnimatedBuilder(
      animation: anim,
      builder: (_, c) => Opacity(opacity: anim.value, child: Transform.translate(offset: Offset(0, (1 - anim.value) * 26), child: c)),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_page) {
      _Page.home => _homePage(),
      _Page.balls => _ballPicker(),
      _Page.howTo => HowToPage(onBack: _home),
      _Page.guide => GuidePage(game: g, onBack: _home),
      _Page.credits => CreditsPage(onBack: _home),
      _Page.admin => AdminPage(game: g, onBack: _home),
      _Page.profile => ProfilePage(game: g, onBack: _home),
    };
    return Stack(children: [
      const Positioned.fill(child: MenuBackdrop()),
      SafeArea(
        child: ScaledBox(
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 22), child: body),
        ),
      ),
    ]);
  }

  /// Üst köşedeki istatistik kutusu: simge + değer + ad.
  Widget _stat(Glyph glyph, String label, String value) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xCC1D1236), Color(0x990F0A22)]),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0x33FFFFFF)),
          ),
          child: Row(children: [
            GlyphIcon(glyph, size: 22, color: uiGold),
            const SizedBox(width: 7),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(value, style: uiText(20, color: const Color(0xFFFFFFFF), italic: true, shadow: false), maxLines: 1),
                Text(label, style: uiText(10, color: uiSoft, w: FontWeight.w700, spacing: 1, shadow: false), maxLines: 1),
              ]),
            ),
          ]),
        ),
      );

  Widget _link(String label, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(label, style: uiText(12, color: uiSoft, spacing: 1.6, w: FontWeight.w700)),
        ),
      );

  Widget _homePage() {
    final inProgress = g.shots > 0;
    final playSub = inProgress ? 'LEVEL ${g.floor}' : (g.bestFloor > 1 ? 'BEST: LEVEL ${g.bestFloor}' : 'READY?');
    return LayoutBuilder(builder: (context, c) {
      final tight = c.maxHeight < 640;
      return Column(
        children: [
          const SizedBox(height: 10),
          _in(0, Row(children: [
            _stat(Glyph.tower, 'BEST LEVEL', '${g.bestFloor}'),
            _stat(Glyph.ball, 'GOALS', '${g.totalGoals}'),
            _stat(Glyph.star, 'SCORE', '${g.bestScore}'),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Sound.setMuted(!Sound.muted);
                g.saveProgress();
                setState(() {});
              },
              child: Container(
                width: 46,
                height: 46,
                margin: const EdgeInsets.only(left: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xCC1D1236), Color(0x990F0A22)]),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0x33FFFFFF)),
                ),
                child: Center(child: GlyphIcon(Sound.muted ? Glyph.soundOff : Glyph.sound, size: 24, color: Sound.muted ? uiRed : uiGold)),
              ),
            ),
          ])),
          const Spacer(flex: 1),
          _in(2, const ModeTag('CHAOS MODE')),
          const SizedBox(height: 2),
          _in(1, Center(child: InkickLogo(width: math.min(c.maxWidth - 40, 300)))),
          if (g.testMode)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('LEVEL SELECT · LEVEL ${g.floor}', style: uiText(13, color: uiRed, spacing: 2, w: FontWeight.w700)),
            ),
          const Spacer(flex: 3),
          _in(3, SkewButton(
            label: inProgress ? 'CONTINUE' : 'PLAY',
            subtitle: playSub,
            glyph: Glyph.ball,
            height: tight ? 76 : 92,
            fontSize: tight ? 40 : 48,
            animate: true,
            onTap: g.closeMenu,
          )),
          SizedBox(height: tight ? 10 : 14),
          _in(4, MenuTile(
            label: 'DAILY CHAOS',
            caption: g.dailyPlayedToday
                ? 'TODAY ${g.dailyBestToday}/${Tower.dailyLevels} · STREAK ${g.dailyStreakShown} DAYS'
                : 'NEW TWISTS EVERY DAY · STREAK ${g.dailyStreakShown} DAYS',
            glyph: Glyph.bolt,
            color: const Color(0xFFD9541E),
            height: tight ? 62 : 74,
            onTap: g.startDaily,
          )),
          const SizedBox(height: 10),
          _in(5, Row(children: [
            Expanded(child: MenuTile(label: 'BALLS', caption: '${g.ballsOpen}/${BallDesign.all.length} UNLOCKED', glyph: Glyph.ball, color: uiTeal, onTap: () => _go(_Page.balls), height: tight ? 70 : 84)),
            const SizedBox(width: 10),
            Expanded(child: MenuTile(label: 'CHAOS GUIDE', caption: 'TWISTS + BOSSES', glyph: Glyph.book, color: uiMagenta, onTap: () => _go(_Page.guide), height: tight ? 70 : 84)),
          ])),
          const SizedBox(height: 10),
          _in(6, Row(children: [
            Expanded(
              child: MenuTile(
                label: 'PROFILE',
                caption: '${g.achievements.length}/${achievementList.length} ACHIEVEMENTS',
                glyph: Glyph.star,
                color: uiPurple,
                onTap: () => _go(_Page.profile),
                height: tight ? 70 : 84,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: MenuTile(label: 'HOW TO PLAY', caption: '6 QUICK STEPS', glyph: Glyph.help, color: uiBlue, onTap: () => _go(_Page.howTo), height: tight ? 70 : 84)),
          ])),
          const Spacer(),
          _in(7, Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _link('CREDITS', () => _go(_Page.credits)),
            // Seviye seçimi yalnızca geliştirme ve web sürümünde: mağaza sürümünde belgelenmemiş gizli menü olmasın.
            // Ekran turu/mağaza görüntüsü alınırken de gizli: görüntüler mağaza sürümüyle birebir aynı olsun.
            if ((kDebugMode || kIsWeb) && !g.tourMode) ...[
              Text('·', style: uiText(12, color: uiSoft)),
              _link('LEVEL SELECT', () => _go(_Page.admin)),
            ],
          ])),
          Text('v1.0.0', style: uiText(11, color: const Color(0xAAB9C2D8), spacing: 1, shadow: false)),
          const SizedBox(height: 10),
        ],
      );
    });
  }

  Widget _ballPicker() {
    return Column(
      children: [
        const SizedBox(height: 22),
        const UiHeader(title: 'BALLS', subtitle: 'Score goals to unlock new balls'),
        const SizedBox(height: 16),
        Expanded(
          child: GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.95,
            children: [
              for (var i = 0; i < BallDesign.all.length; i++) _ballCard(i),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SkewButton.color(label: 'BACK', glyph: Glyph.back, color: uiPurple, onTap: _home),
        const SizedBox(height: 20),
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
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xE61D1236), Color(0xE60F0A22)]),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? uiGold : const Color(0x33FFFFFF), width: selected ? 3 : 1),
          boxShadow: selected ? const [BoxShadow(color: Color(0x66FFD23F), blurRadius: 14)] : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Opacity(
              opacity: open ? 1 : 0.3,
              child: SizedBox(width: 76, height: 76, child: CustomPaint(painter: _BallPainter(d))),
            ),
            const SizedBox(height: 8),
            Text(d.name.toUpperCase(), style: uiText(17, italic: true, spacing: 1)),
            Text(open ? (selected ? 'SELECTED' : 'SELECT') : '${d.unlockGoals} GOALS',
                style: uiText(12, color: open ? (selected ? uiGold : uiSoft) : uiRed, w: FontWeight.w700, spacing: 1)),
          ],
        ),
      ),
    );
  }
}

/// Oyun sırasında üstte ortada küçük duraklat düğmesi.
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
