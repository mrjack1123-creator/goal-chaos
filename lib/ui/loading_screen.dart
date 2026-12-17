import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import 'ui_kit.dart';

/// Oyun (3B modeller, dokular) hazırlanırken gösterilen açılış ekranı.
/// Eskiden bu sürede düz mavi ekran görünüyordu.
class LoadingScreen extends StatefulWidget {
  /// Yükleme başarısız olduysa true: ipucu yerine "TRY AGAIN" çıkar.
  final ValueListenable<bool> failed;
  final VoidCallback onRetry;
  const LoadingScreen({super.key, required this.failed, required this.onRetry});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B1A33), Color(0xFF1F6E35)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(children: [
              Text('GOAL CHAOS',
                  style: TextStyle(
                    fontFamily: 'Barlow',
                    fontSize: 48 * 1.12, // uiText ile aynı ölçek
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
              Text('GOAL CHAOS', style: uiText(48, color: uiGold, w: FontWeight.w900, italic: true, spacing: 2)),
            ]),
            const SizedBox(height: 28),
            // Zıplayan üç top.
            AnimatedBuilder(
              animation: _c,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Transform.translate(
                        offset: Offset(0, -10 * math.max(0, math.sin((_c.value * 2 - i * 0.25) * math.pi))),
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFFFF),
                            shape: BoxShape.circle,
                            border: Border.all(color: uiInk, width: 2.5),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            ValueListenableBuilder<bool>(
              valueListenable: widget.failed,
              builder: (context, failed, _) => failed
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('The stadium could not be loaded.', style: uiText(15, color: uiSoft)),
                      const SizedBox(height: 16),
                      SizedBox(width: 220, child: UiButton(label: 'TRY AGAIN', color: uiTeal, small: true, onTap: widget.onRetry)),
                    ])
                  : Text('Preparing the stadium…', style: uiText(14, color: uiSoft, spacing: 1)),
            ),
          ],
        ),
      ),
    );
  }
}
