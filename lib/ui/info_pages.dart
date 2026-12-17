import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import '../game/achievements.dart';
import '../game/inkick_game.dart';
import '../physics/tower.dart';
import 'glyphs.dart';
import 'ui_kit.dart';

/// NASIL OYNANIR: kısa, resimsiz adımlar.
class HowToPage extends StatelessWidget {
  final VoidCallback onBack;
  const HowToPage({super.key, required this.onBack});

  static const _steps = [
    ('1', 'DRAW', 'Put your finger on the ball, draw a curve toward the goal, then let go. The ball goes where your line ends.'),
    ('2', 'ADD CURVE', 'The more you bend the line, the more the ball curves in the air. Bend it around the wall!'),
    ('3', 'RAISE IT', 'The higher your line ends on screen, the higher the ball flies. Draw upward to clear the wall.'),
    ('4', 'ADVANCE', 'Every goal takes you to the next level. You get 3 tries per level; miss all three and the game is over.'),
    ('5', 'EXPECT CHAOS', 'From level 3, most levels have a twist, shown on a card before you shoot. Every fifth level is a boss level instead.'),
    ('6', 'ADRENALINE', 'Great goals fill the adrenaline bar. When it is full, your next shot is much faster.'),
  ];

  @override
  Widget build(BuildContext context) {
    return UiPage(
      title: 'HOW TO PLAY',
      onBack: onBack,
      child: Column(children: [
        for (final s in _steps)
          UiCard(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: uiGold, shape: BoxShape.circle, border: Border.all(color: uiInk, width: 2)),
                child: Text(s.$1, style: uiText(17, color: uiInk, w: FontWeight.w900).copyWith(shadows: const [])),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.$2, style: uiText(16, color: uiGold, spacing: 1)),
                  const SizedBox(height: 3),
                  Text(s.$3, style: uiText(13, w: FontWeight.w600, color: const Color(0xFFE6EAF5)).copyWith(shadows: const [])),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// CHAOS GUIDE: bütün boss'lar ve şakalar, ilk görüldükleri bölümle. Hepsi baştan açıktır.
class GuidePage extends StatelessWidget {
  final InkickGame game;
  final VoidCallback onBack;
  const GuidePage({super.key, required this.game, required this.onBack});

  static const bossHints = {
    5: 'Stands alone in the wall; its long neck blocks shots over the top.',
    10: 'They jump very high; when they jump, the gap beneath opens.',
    15: 'Lies on the ground and stops low shots. The top corners are open.',
    20: 'A giant keeper: slow, but with very long arms.',
    25: 'Final test: reaches the crossbar but cannot dive low. Defended by a wall of lizard men.',
  };

  @override
  Widget build(BuildContext context) {
    return UiPage(
      title: 'CHAOS GUIDE',
      subtitle: 'The number is the level where each one first appears.\nYour best level: ${game.bestFloor}',
      onBack: onBack,
      child: Column(children: [
        Align(alignment: Alignment.centerLeft, child: Text('BOSSES', style: uiText(13, color: uiGold, spacing: 3))),
        const SizedBox(height: 6),
        for (final e in InkickGame.bossNames.entries) _LevelRow(e.key, e.value, bossHints[e.key]!, border: uiGold),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: Text('TWISTS', style: uiText(13, color: uiGold, spacing: 3))),
        const SizedBox(height: 6),
        for (final e in InkickGame.prankIntro.entries) _LevelRow(e.key, e.value.title, e.value.hint),
      ]),
    );
  }
}

/// Rehber ve alıştırma satırı: bölüm numarası, ad, açıklama. [onTap] varsa dokununca oynanır.
class _LevelRow extends StatelessWidget {
  final int level;
  final String title, hint;
  final Color border;
  final VoidCallback? onTap;
  const _LevelRow(this.level, this.title, this.hint, {this.border = const Color(0x55FFFFFF), this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: UiCard(
          border: border,
          child: Row(children: [
            Container(
              width: 44,
              alignment: Alignment.center,
              child: Text('$level', style: uiText(22, color: uiGold, w: FontWeight.w900, italic: true)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: uiText(15, spacing: 0.8)),
                const SizedBox(height: 2),
                Text(hint, style: uiText(12, w: FontWeight.w600, color: const Color(0xFFE6EAF5)).copyWith(shadows: const [])),
              ]),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              Text('PLAY', style: uiText(14, color: uiTeal, italic: true, spacing: 1)),
            ],
          ]),
        ),
      );
}

/// PRACTICE: her oyuncuya ilk açılıştan beri açık. Seçilen şaka ya da boss hemen oynanır.
class PracticePage extends StatelessWidget {
  final InkickGame game;
  final VoidCallback onBack;
  const PracticePage({super.key, required this.game, required this.onBack});

  @override
  Widget build(BuildContext context) => UiPage(
        title: 'PRACTICE',
        subtitle: 'Try any boss or twist with unlimited shots.\nGoals here do not count toward score, balls or achievements.',
        onBack: onBack,
        child: Column(children: [
          Align(alignment: Alignment.centerLeft, child: Text('BOSSES', style: uiText(13, color: uiGold, spacing: 3))),
          const SizedBox(height: 6),
          for (final e in InkickGame.bossNames.entries)
            _LevelRow(e.key, e.value, GuidePage.bossHints[e.key]!, border: uiGold, onTap: () => game.startPractice(e.key)),
          const SizedBox(height: 6),
          Align(alignment: Alignment.centerLeft, child: Text('TWISTS', style: uiText(13, color: uiGold, spacing: 3))),
          const SizedBox(height: 6),
          for (final e in InkickGame.prankIntro.entries)
            _LevelRow(e.key, e.value.title, e.value.hint, onTap: () => game.startPractice(e.key)),
        ]),
      );
}

/// EMEĞİ GEÇENLER: metin `EMEGI_GECENLER.md` dosyasının "Ekrana girecek metin" bölümünden okunur;
/// böylece dosyaya eklenen her eser ekrana kendiliğinden girer.
class CreditsPage extends StatefulWidget {
  final VoidCallback onBack;
  const CreditsPage({super.key, required this.onBack});

  @override
  State<CreditsPage> createState() => _CreditsPageState();
}

class _CreditsPageState extends State<CreditsPage> {
  late final Future<List<String>> _lines = _load();

  static Future<List<String>> _load() async {
    final raw = await rootBundle.loadString('CREDITS.md');
    final all = raw.split('\n');
    final start = all.indexWhere((l) => l.startsWith('## Credits text'));
    if (start < 0) return all;
    final out = <String>[];
    for (var i = start + 1; i < all.length; i++) {
      if (all[i].startsWith('---')) break;
      out.add(all[i]);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return UiPage(
      title: 'CREDITS',
      onBack: widget.onBack,
      child: FutureBuilder<List<String>>(
        future: _lines,
        builder: (context, snap) {
          if (!snap.hasData) return Text('Loading…', style: uiText(14, color: uiSoft));
          // Önce satırları öğelere topla: kısa satırlara bölünmüş paragraf ve madde devam satırları birleşir.
          final items = <(String, String)>[]; // (tür: h/b/p, metin)
          var cont = false;
          for (final l in snap.data!) {
            final t = l.trim();
            if (t.isEmpty) {
              cont = false;
              continue;
            }
            final plain = t.replaceAll('**', '');
            if (t.startsWith('**') && t.endsWith('**')) {
              items.add(('h', plain));
              cont = false;
            } else if (t.startsWith('- ')) {
              items.add(('b', plain.substring(2)));
              cont = true;
            } else if (cont && items.isNotEmpty && (l.startsWith(' ') || items.last.$1 == 'p')) {
              items[items.length - 1] = (items.last.$1, '${items.last.$2} $plain');
            } else {
              items.add(('p', plain));
              cont = true;
            }
          }
          final children = <Widget>[];
          for (final it in items) {
            if (it.$1 == 'h') {
              final first = children.isEmpty;
              children.add(Padding(
                padding: EdgeInsets.only(top: first ? 0 : 16, bottom: 6),
                child: Text(it.$2, textAlign: TextAlign.center, style: uiText(first ? 26 : 15, color: uiGold, spacing: first ? 2 : 3)),
              ));
            } else {
              final bullet = it.$1 == 'b';
              children.add(Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(it.$2,
                    textAlign: TextAlign.center,
                    style: uiText(bullet ? 13 : 12, w: FontWeight.w600, color: bullet ? const Color(0xFFE6EAF5) : uiSoft)
                        .copyWith(shadows: const [])),
              ));
            }
          }
          return Column(children: children);
        },
      ),
    );
  }
}

/// PROFİL: istatistikler ve başarılar.
class ProfilePage extends StatelessWidget {
  final InkickGame game;
  final VoidCallback onBack;
  const ProfilePage({super.key, required this.game, required this.onBack});

  Widget _stat(String label, String value) => Expanded(
        child: Container(
          margin: const EdgeInsets.all(3),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xE61D1236), Color(0xE60F0A22)]),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0x33FFFFFF)),
          ),
          child: Column(children: [
            Text(value, style: uiText(24, color: uiGold, italic: true, shadow: false), maxLines: 1),
            Text(label, textAlign: TextAlign.center, style: uiText(10, color: uiSoft, w: FontWeight.w700, spacing: 0.8, shadow: false)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final g = game;
    final hit = g.totalShots == 0 ? 0 : (g.totalGoals * 100 / g.totalShots).round();
    return UiPage(
      title: 'PROFILE',
      subtitle: '${g.achievements.length} / ${achievementList.length} achievements unlocked',
      onBack: onBack,
      child: Column(children: [
        Row(children: [_stat('TOTAL GOALS', '${g.totalGoals}'), _stat('SHOTS', '${g.totalShots}'), _stat('ACCURACY', '$hit%')]),
        Row(children: [_stat('BEST STREAK', '${g.bestStreak}'), _stat('TOP CORNERS', '${g.topCorners}'), _stat('BEST LEVEL', '${g.bestFloor}')]),
        Row(children: [
          _stat('BEST SCORE', '${g.bestScore}'),
          _stat('DAY STREAK', '${g.dailyStreakShown}'),
          _stat('DAILY BEST', '${g.dailyBestEver}/${Tower.dailyLevels}'),
        ]),
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerLeft, child: Text('ACHIEVEMENTS', style: uiText(13, color: uiGold, spacing: 3))),
        const SizedBox(height: 6),
        for (final a in achievementList)
          Builder(builder: (context) {
            final open = g.achievements.contains(a.id);
            return UiCard(
              border: open ? uiGold : const Color(0x55FFFFFF),
              child: Row(children: [
                GlyphIcon(Glyph.star, size: 26, color: open ? uiGold : const Color(0x55FFFFFF)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.title, style: uiText(15, color: open ? const Color(0xFFFFFFFF) : uiSoft, spacing: 0.8)),
                    Text(a.desc, style: uiText(12, w: FontWeight.w600, color: open ? const Color(0xFFE6EAF5) : const Color(0x99B9C2D8)).copyWith(shadows: const [])),
                  ]),
                ),
              ]),
            );
          }),
      ]),
    );
  }
}
