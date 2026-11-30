import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/inkick_game.dart';
import '../game/scene3d.dart';
import '../game/sound.dart';
import '../physics/vec3.dart';

const _ink = Color(0xFF160B1C);
const _gold = Color(0xFFFFD23F);
const _teal = Color(0xFF14B8A6);

TextStyle _txt(double size, {Color color = const Color(0xFFFFFFFF), FontWeight w = FontWeight.w800,
        bool italic = false, double spacing = 0}) =>
    TextStyle(
      fontSize: size,
      fontWeight: w,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color,
      letterSpacing: spacing,
      decoration: TextDecoration.none,
      shadows: const [Shadow(blurRadius: 8, color: Color(0xAA000000), offset: Offset(0, 3))],
    );

/// Ana menü: oyna, top seçimi, ses, en iyi skor. Sahne arkada yaşamaya devam eder.
class MainMenu extends StatefulWidget {
  final InkickGame game;
  const MainMenu({super.key, required this.game});

  @override
  State<MainMenu> createState() => _MainMenuState();
}

class _MainMenuState extends State<MainMenu> {
  bool _balls = false;

  InkickGame get g => widget.game;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xB30B0618),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: SafeArea(child: _balls ? _ballPicker() : _home()),
    );
  }

  Widget _home() {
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
                  ..color = _ink,
              )),
          Text('INKICK', style: _txt(64, color: _gold, w: FontWeight.w900, italic: true, spacing: 2)),
        ]),
        Text('ÇİZ · FALSO VER · GOL!', style: _txt(14, spacing: 3, color: const Color(0xFFB9C2D8))),
        const Spacer(flex: 2),
        _Button(label: 'OYNA', color: _gold, textColor: _ink, big: true, onTap: () {
          g.closeMenu();
        }),
        const SizedBox(height: 14),
        _Button(label: 'TOPLAR', color: _teal, onTap: () => setState(() => _balls = true)),
        const SizedBox(height: 14),
        _Button(
          label: Sound.muted ? 'SES: KAPALI' : 'SES: AÇIK',
          color: const Color(0xFF3B2A55),
          onTap: () {
            Sound.setMuted(!Sound.muted);
            g.saveProgress();
            setState(() {});
          },
        ),
        const Spacer(),
        Text('EN İYİ SKOR  ${g.bestScore}', style: _txt(15, color: _gold, spacing: 1.5)),
        const SizedBox(height: 4),
        Text('TOPLAM GOL  ${g.totalGoals}', style: _txt(13, color: const Color(0xFFB9C2D8), spacing: 1.5)),
        const SizedBox(height: 28),
      ],
    );
  }

  Widget _ballPicker() {
    return Column(
      children: [
        const SizedBox(height: 28),
        Text('TOPLAR', style: _txt(34, color: _gold, w: FontWeight.w900, italic: true)),
        Text('Gol attıkça yeni toplar açılır', style: _txt(13, color: const Color(0xFFB9C2D8))),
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
        _Button(label: 'GERİ', color: const Color(0xFF3B2A55), onTap: () => setState(() => _balls = false)),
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
          border: Border.all(color: selected ? _gold : const Color(0x55FFFFFF), width: selected ? 3 : 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Opacity(
              opacity: open ? 1 : 0.3,
              child: SizedBox(width: 76, height: 76, child: CustomPaint(painter: _BallPainter(d))),
            ),
            const SizedBox(height: 10),
            Text(d.name.toUpperCase(), style: _txt(14, spacing: 1)),
            Text(open ? (selected ? 'SEÇİLİ' : 'SEÇ') : '${d.unlockGoals} GOL',
                style: _txt(11, color: open ? (selected ? _gold : const Color(0xFFB9C2D8)) : const Color(0xFFFF8A8A))),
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

class _Button extends StatelessWidget {
  final String label;
  final Color color;
  final Color textColor;
  final bool big;
  final VoidCallback onTap;
  const _Button(
      {required this.label, required this.color, required this.onTap, this.textColor = const Color(0xFFFFFFFF), this.big = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: big ? 64 : 52,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _ink, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 5), blurRadius: 0)],
        ),
        child: Text(label,
            style: _txt(big ? 26 : 18, color: textColor, w: FontWeight.w900, italic: true, spacing: 1.5)
                .copyWith(shadows: const [])),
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
    const n = 30;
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
      ..color = _ink);
    canvas.drawCircle(c.translate(-r * 0.35, -r * 0.4), r * 0.16, Paint()..color = const Color(0x88FFFFFF));
  }

  @override
  bool shouldRepaint(covariant _BallPainter old) => old.design != design;
}
