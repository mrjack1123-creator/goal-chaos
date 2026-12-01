import 'package:flutter/widgets.dart';

import '../game/inkick_game.dart';
import '../physics/free_kick.dart' show Prank;
import 'ui_kit.dart';

/// TEST MENÜSÜ: geliştirici ve mağaza incelemecisi için. Her kata, her boss'a ve her şakaya
/// hemen gidilir. Test modunda rekor, skor ve toplar kaydedilmez.
class AdminPage extends StatefulWidget {
  final InkickGame game;
  final VoidCallback onBack;
  const AdminPage({super.key, required this.game, required this.onBack});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final Set<Prank> _sel = {};
  bool _confirmReset = false;

  InkickGame get g => widget.game;

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Align(alignment: Alignment.centerLeft, child: Text(t, style: uiText(13, color: uiGold, spacing: 3))),
      );

  @override
  Widget build(BuildContext context) {
    final bossFloors = InkickGame.bossNames.keys.toSet();
    return UiPage(
      title: 'TEST MENÜSÜ',
      subtitle: 'Hızlı test için. Test modunda rekor, skor ve toplar kaydedilmez.',
      onBack: widget.onBack,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _label('BÖLÜME GİT'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var f = 1; f <= 25; f++)
            UiChip(
              label: '$f',
              width: 50,
              color: bossFloors.contains(f) ? const Color(0xFF8E2A5B) : uiPurple,
              selected: g.testMode && g.floor == f,
              onTap: () => g.adminJump(f),
            ),
          for (final f in const [30, 40, 50])
            UiChip(label: '$f', width: 50, onTap: () => g.adminJump(f), selected: g.testMode && g.floor == f),
        ]),
        _label('BOSS\'A GİT'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in InkickGame.bossNames.entries)
            UiChip(label: '${e.key} · ${e.value}', color: const Color(0xFF8E2A5B), onTap: () => g.adminJump(e.key)),
        ]),
        _label('ŞAKA SEÇ (birden çok seçilebilir)'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in Prank.values)
            UiChip(
              label: p.title,
              selected: _sel.contains(p),
              onTap: () => setState(() => _sel.contains(p) ? _sel.remove(p) : _sel.add(p)),
            ),
        ]),
        const SizedBox(height: 12),
        UiButton(
          label: _sel.isEmpty ? 'ŞAKASIZ BAŞLA (BÖLÜM 3)' : 'SEÇİLİ ${_sel.length} ŞAKAYLA BAŞLA',
          color: uiTeal,
          small: true,
          onTap: () => g.adminJump(3, pranks: {..._sel}),
        ),
        _label('SEÇENEKLER'),
        UiButton(
          label: g.autoPlay ? 'BOT OYNUYOR: AÇIK (izle)' : 'BOT OYNASIN (izle): KAPALI',
          color: g.autoPlay ? uiTeal : uiPurple,
          small: true,
          onTap: () => setState(() {
            g.autoPlay = !g.autoPlay;
            if (g.autoPlay) g.testMode = true;
          }),
        ),
        const SizedBox(height: 10),
        UiButton(
          label: g.infiniteTries ? 'SINIRSIZ DENEME: AÇIK' : 'SINIRSIZ DENEME: KAPALI',
          color: g.infiniteTries ? uiTeal : uiPurple,
          small: true,
          onTap: () => setState(() => g.infiniteTries = !g.infiniteTries),
        ),
        const SizedBox(height: 10),
        UiButton(
          label: 'TEST MODUNDAN ÇIK (NORMAL OYUN)',
          color: uiPurple,
          small: true,
          onTap: () {
            g.autoPlay = false;
            g.adminExit();
            setState(() {});
          },
        ),
        const SizedBox(height: 10),
        UiButton(
          label: _confirmReset ? 'EMİN MİSİN? TEKRAR DOKUN' : 'İLERLEMEYİ SIFIRLA',
          color: _confirmReset ? const Color(0xFFB3261E) : uiPurple,
          small: true,
          onTap: () async {
            if (!_confirmReset) {
              setState(() => _confirmReset = true);
              return;
            }
            await g.adminResetProgress();
            setState(() => _confirmReset = false);
          },
        ),
        const SizedBox(height: 6),
      ]),
    );
  }
}
