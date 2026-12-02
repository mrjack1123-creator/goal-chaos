import '../physics/ball.dart';
import '../physics/free_kick.dart';
import '../physics/shot_fitter.dart';

/// Gol dökümündeki tek satır (ör. "Doksan +150").
class ScoreItem {
  final String label;
  final int points;
  const ScoreItem(this.label, this.points);
}

/// Bir golün puan dökümü ve tribüne etkisi.
class ShotReport {
  final List<ScoreItem> items;

  /// Bu golle birlikte arka arkaya kaç gol oldu.
  final int streak;
  final double multiplier;

  const ShotReport(this.items, this.streak, this.multiplier);

  int get base => items.fold(0, (s, i) => s + i.points);
  int get total => (base * multiplier).round();

  /// Seri adı: arka arkaya gol attıkça büyür.
  String get tier => tierName(streak);

  static String tierName(int streak) => switch (streak) {
        <= 1 => 'WARMING UP!',
        2 => 'DOUBLE!',
        3 => 'HAT-TRICK!',
        4 => 'UNSTOPPABLE!',
        _ => 'LEGENDARY!',
      };
}

/// Puan kuralları. Metinler geçici Türkçe; ileride dil dosyasına taşınacak.
class Scoring {
  Scoring._();

  static const int goal = 100;
  static const int topCorner = 150;
  static const int offThePost = 75;
  static const int beatTheWall = 50;
  static const int maxCurveBonus = 80;
  static const int bossBeaten = 200;
  static const int rocket = 50;

  /// Seri çarpanı: ×1, ×1.5, ×2, ×2.5, en çok ×3.
  static double multiplierFor(int streak) =>
      (1 + 0.5 * (streak - 1)).clamp(1.0, 3.0);

  /// Puanın tribün coşkusuna (0..1) katkısı.
  static double hypeGain(int total) => (total / 1100).clamp(0.0, 0.6);

  /// Golün adrenaline katkısı: sıradan gol az, doksan + falso çok doldurur.
  static double adrenalineGain(int total) => ((total - 60) / 600).clamp(0.0, 1.0);

  static ShotReport goalReport({
    required FlightSim sim,
    required Shot shot,
    required int streak,
  }) {
    final items = <ScoreItem>[const ScoreItem('Goal', goal)];
    if (sim.topCorner) items.add(const ScoreItem('Top corner', topCorner));
    if (sim.offThePost) items.add(const ScoreItem('Off the post', offThePost));

    final curve = shot.sideSpin.abs() / ShotFitter.maxSpin;
    if (curve > 0.3) {
      items.add(ScoreItem('Curve', (curve * maxCurveBonus).round()));
    }

    final setup = sim.setup;
    if (setup.wallCount > 0) {
      for (final p in sim.trail) {
        if (p.z >= FreeKickSetup.wallDistance) {
          final over = p.y - BallPhysics.radius >= FreeKickSetup.wallHeight - 0.05;
          items.add(ScoreItem(over ? 'Over the wall' : 'Around the wall', beatTheWall));
          break;
        }
      }
    }
    if (setup.hasGiraffe) items.add(const ScoreItem('Giraffe beaten', bossBeaten));
    if (setup.bearKeeper) items.add(const ScoreItem('Bear beaten', bossBeaten));
    if (setup.crocKeeper) items.add(const ScoreItem('Crocodile beaten', bossBeaten));
    if (setup.trollKeeper) {
      items.add(const ScoreItem('Troll beaten', bossBeaten));
    } else if (setup.lizardWall) {
      items.add(const ScoreItem('Lizard men beaten', bossBeaten));
    }
    if (shot.speed > ShotFitter.speed + 5) items.add(const ScoreItem('Rocket shot', rocket));
    return ShotReport(items, streak, multiplierFor(streak));
  }
}
