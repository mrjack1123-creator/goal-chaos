// Denge botu: her kata binlerce sanal atış yapar, gol oranını çıkarır.
//
// Normal `flutter test` içinde atlanır (uzun sürer). Çalıştırmak için:
//   $env:DENGE = "1"; flutter test test/denge_botu_test.dart
// DENGE_MIN: ilk kat (varsayılan 1).
// İsteğe bağlı: DENGE_N (her hücre için atış sayısı, varsayılan 120), DENGE_KAT (en üst kat, varsayılan 30).
//
// Bot "bilgili oyuncu"dur: şaka kartını okur (ters falsoyu telafi eder), kaleciyi görür
// (görünmez kaleci hariç), barajın üstünden ya da yanından geçen bir atış seçer.
// Seviyeler nişan hatasıyla ayrılır (usta / iyi / orta / acemi).
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:inkick/physics/auto_player.dart';
import 'package:inkick/physics/free_kick.dart';
import 'package:inkick/physics/tower.dart';

class _Level {
  final String name;
  final double sigma; // nişan hatası (m)
  const _Level(this.name, this.sigma);
}

const _levels = [_Level('usta', 0.15), _Level('iyi', 0.4), _Level('orta', 0.8), _Level('acemi', 1.3)];

void main() {
  final enabled = Platform.environment['DENGE'] != null;
  final n = int.tryParse(Platform.environment['DENGE_N'] ?? '') ?? 120;
  final maxFloor = int.tryParse(Platform.environment['DENGE_KAT'] ?? '') ?? 30;
  final minFloor = int.tryParse(Platform.environment['DENGE_MIN'] ?? '') ?? 1;

  test('denge botu: kat başına gol oranı', () {
    final out = StringBuffer();
    out.writeln('\nKAT  ŞAKALAR / BOSS                         usta   iyi   orta  acemi |  orta: kurt. baraj direk dışarı | 3 hakta geçme (orta)');
    for (var floor = minFloor; floor <= maxFloor; floor++) {
      final rates = <double>[];
      var saved = 0, wall = 0, post = 0, miss = 0, total = 0;
      String label = '';
      for (final lv in _levels) {
        final rng = math.Random(floor * 1000 + lv.sigma.hashCode % 997);
        var goals = 0;
        var lastX = 0.0;
        for (var i = 0; i < n; i++) {
          var st = Tower.setupFor(floor, rng);
          if (st.pranks.contains(Prank.slidingGoal)) {
            lastX = Tower.slideGoalX(rng, lastX);
            st = st.withGoalX(lastX);
          }
          if (i == 0) {
            label = Tower.isBoss(floor)
                ? 'BOSS ${Tower.bossNames.values.toList()[((floor - 1) ~/ 5) % 5]}'
                : (st.pranks.isEmpty ? '—' : st.pranks.map((p) => p.title).join(' + '));
          }
          final probe = FlightSim(st);
          final shot = AutoPlayer.pick(st, probe, rng, lv.sigma);
          final sim = FlightSim(st, shot);
          while (sim.outcome == null && sim.time < 5) {
            sim.advance(0.05);
          }
          final o = sim.outcome ?? Outcome.miss;
          if (o == Outcome.goal) goals++;
          if (lv.name == 'orta') {
            total++;
            switch (o) {
              case Outcome.saved:
                saved++;
              case Outcome.wall:
                wall++;
              case Outcome.post:
                post++;
              case Outcome.miss:
                miss++;
              case Outcome.goal:
                break;
            }
          }
        }
        rates.add(goals / n);
      }
      String pct(double v) => '${(v * 100).round()}%'.padLeft(4);
      String share(int c) => '${(c * 100 / math.max(1, total)).round()}%'.padLeft(4);
      final pass = 1 - math.pow(1 - rates[2], 3);
      out.writeln('${floor.toString().padLeft(3)}  ${label.padRight(34)}  ${rates.map(pct).join('  ')}  |  '
          '${share(saved)}  ${share(wall)}  ${share(post)}  ${share(miss)}  |  ${pct(pass.toDouble())}');
    }
    // ignore: avoid_print
    print(out);
  }, skip: enabled ? false : 'DENGE=1 ile çalışır (uzun sürer)', timeout: const Timeout(Duration(minutes: 40)));
}
