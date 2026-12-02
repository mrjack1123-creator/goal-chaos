import 'dart:math' as math;

import 'free_kick.dart';

/// Trol Kulesi kuralları (tasarım 4.0): hangi katta hangi boss ve şaka çıkar, kat nasıl kurulur.
/// Saf Dart: oyundan bağımsız olduğu için denge botu ve testler de aynı kuralları kullanır.
class Tower {
  Tower._();

  /// Şaka tanıtım katları (şaka rehberi de bunu kullanır).
  static const prankIntro = <int, Prank>{
    3: Prank.reverseSpin,
    4: Prank.storm,
    6: Prank.ice,
    7: Prank.teleportWall,
    8: Prank.twinKeeper,
    9: Prank.slidingGoal,
    11: Prank.narrowGoal,
    12: Prank.invisibleKeeper,
    13: Prank.rubberPosts,
    14: Prank.balloons,
    16: Prank.giantBall,
    17: Prank.miniBall,
    18: Prank.timedShot,
    19: Prank.wetBall,
    21: Prank.tiltCam,
    22: Prank.mirrorScreen,
    23: Prank.giantWall,
    24: Prank.twoBalls,
  };

  /// Boss katları: 5 zürafa, 10 kertenkeleler, 15 timsah, 20 ayı, 25 trol (sonra başa döner).
  static const bossNames = <int, String>{
    5: 'ZÜRAFA',
    10: 'KERTENKELE ADAMLAR',
    15: 'TİMSAH',
    20: 'AYI',
    25: 'TROL',
  };

  static bool isBoss(int floor) => floor % 5 == 0;

  /// Günün Trolü: her gün herkese aynı 6 bölüm (5 normal + sonda boss).
  static const dailyLevels = 6;
  static const _dailyFloors = [4, 7, 9, 12, 14]; // boss olmayan zorluk basamakları

  /// Bugünün anahtarı (yyyyMMdd). Test için [d] verilebilir.
  static int dayKey([DateTime? d]) {
    final t = d ?? DateTime.now();
    return t.year * 10000 + t.month * 100 + t.day;
  }

  /// [day] gününün [level]. bölümü (0'dan). Aynı gün aynı sonuç: internetsiz.
  static FreeKickSetup dailySetup(int day, int level) {
    final rng = math.Random(day * 31 + level * 7919);
    if (level >= dailyLevels - 1) {
      // Boss: günün sırasına göre beş boss'tan biri.
      return setupFor(5 * (1 + day % 5), rng);
    }
    final all = [...Prank.values]..shuffle(math.Random(day * 131 + level));
    final picked = _pick(all, 2);
    return setupFor(_dailyFloors[level], rng, testPranks: picked);
  }

  /// Tek başına bile zorlayan şakalar; ikisi aynı katta birleşmez.
  static const hardPranks = {Prank.twinKeeper, Prank.narrowGoal, Prank.giantBall, Prank.invisibleKeeper, Prank.giantWall};

  /// Görüntüyü bozan şakalar; ikisi aynı bölümde birleşmez.
  static const viewPranks = {Prank.mirrorScreen, Prank.tiltCam};

  /// Karışık sıralı listeden [n] şakayı kurallara uyarak seçer: en çok bir zor, en çok bir görüntü şakası,
  /// dev ve mini top birlikte olmaz, ıslak top ters falsoyla birleşmez.
  static Set<Prank> _pick(List<Prank> shuffled, int n) {
    final out = <Prank>{};
    for (final p in shuffled) {
      if (out.length >= n) break;
      if (hardPranks.contains(p) && out.any(hardPranks.contains)) continue;
      if (viewPranks.contains(p) && out.any(viewPranks.contains)) continue;
      if ((p == Prank.giantBall && out.contains(Prank.miniBall)) || (p == Prank.miniBall && out.contains(Prank.giantBall))) continue;
      if ((p == Prank.wetBall && out.contains(Prank.reverseSpin)) || (p == Prank.reverseSpin && out.contains(Prank.wetBall))) continue;
      out.add(p);
    }
    return out;
  }

  /// [floor] bölümünün şakaları. 1–2 şakasız; boss katları şakasız (boss yeter);
  /// tanıtım katlarında her şaka bir kez tek başına gelir; sonra ikişer şaka rastgele birleşir.
  static Set<Prank> pranksFor(int floor, [int runSeed = 1]) {
    if (floor <= 2 || isBoss(floor)) return const {};
    final first = prankIntro[floor];
    if (first != null) return {first};
    final r = math.Random(floor * 7919 + runSeed);
    final all = [...Prank.values]..shuffle(r);
    // 1–10: tek şaka; 11–35: iki; 36 ve sonrası (ikinci tur): üç şaka.
    return _pick(all, floor < 11 ? 1 : (floor < 36 ? 2 : 3));
  }

  /// [floor] katının pozisyonunu kurar (top yeri, mesafe, baraj, boss).
  /// [testPranks] verilirse (test menüsü) katın kendi şakaları yerine onlar kullanılır.
  static FreeKickSetup setupFor(int floor, math.Random rng, {int runSeed = 1, Set<Prank>? testPranks}) {
    final spot = floor - 1;
    final boss = isBoss(floor);
    // Boss sırası (tasarım 4.6): zürafa, kertenkeleler, timsah, ayı, trol (kertenkele barajıyla).
    final kind = (spot ~/ 5) % 5; // 0 zürafa, 1 kertenkeleler, 2 timsah, 3 ayı, 4 trol + kertenkeleler
    final troll = boss && kind == 4;
    final lizards = boss && (kind == 1 || troll); // son sınav: trol kertenkele barajıyla gelir
    final croc = boss && kind == 2;
    final bear = boss && kind == 3;
    final giraffe = boss && kind == 0;
    // Boss katlarında (zürafa, kertenkeleler) kaleci de bir kademe daha iyidir.
    final keeper = KeeperSkill.forFloor(boss ? floor + 8 : floor);
    return FreeKickSetup.standard(
      keeper: keeper,
      ballX: rng.nextDouble() * 12 - 6,
      distance: 18 + rng.nextDouble() * 9,
      wallCount: giraffe ? 1 : (lizards ? 4 : 3 + rng.nextInt(3)), // boss zürafa tek başına baraj (tasarım 4.6)
      giraffe: giraffe,
      bear: bear,
      croc: croc,
      lizards: lizards,
      troll: troll,
      pranks: boss ? const {} : (testPranks ?? pranksFor(floor, runSeed)),
    );
  }

  /// Kayan kale: yeni kale ortası; her seferinde öncekinin tersi yana, 1,6–3,2 m.
  static double slideGoalX(math.Random rng, double lastGoalX) =>
      (lastGoalX >= 0 ? -1.0 : 1.0) * (1.6 + rng.nextDouble() * 1.6);
}
