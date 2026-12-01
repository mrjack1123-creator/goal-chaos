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
import 'package:inkick/physics/ball.dart';
import 'package:inkick/physics/free_kick.dart';
import 'package:inkick/physics/shot_fitter.dart';
import 'package:inkick/physics/tower.dart';
import 'package:inkick/physics/vec3.dart';

class _Level {
  final String name;
  final double sigma; // nişan hatası (m)
  const _Level(this.name, this.sigma);
}

const _levels = [_Level('usta', 0.15), _Level('iyi', 0.4), _Level('orta', 0.8), _Level('acemi', 1.3)];

/// Atış, barajın üstünden ya da yanından geçiyor mu? (Topun barajın hizasındaki yeri.)
bool _clearsWall(FreeKickSetup st, Shot shot) {
  if (st.wallCount == 0) return true;
  final tr = ShotFitter.trajectory(st, shot);
  Vec3? at;
  for (var i = 1; i < tr.length; i++) {
    if (tr[i].z >= FreeKickSetup.wallDistance) {
      at = tr[i - 1].lerp(tr[i], (FreeKickSetup.wallDistance - tr[i - 1].z) / (tr[i].z - tr[i - 1].z));
      break;
    }
  }
  if (at == null) return true;
  for (var i = 0; i < st.wallCount; i++) {
    var h = st.lizardWall ? 2.35 : FreeKickSetup.wallPlayerHeight(i);
    if (st.hasGiraffe && i == st.giraffeIndex) h = FreeKickSetup.giraffeHeight;
    if ((at.x - st.wallPlayerX(i)).abs() < FreeKickSetup.wallPlayerWidth / 2 + BallPhysics.radius && at.y < h + 0.15) {
      return false;
    }
  }
  return true;
}

/// Bir oyuncunun bu pozisyon için seçeceği atış.
Shot _pickShot(FreeKickSetup st, FlightSim probe, math.Random rng, double sigma) {
  final gx = st.goalX, hw = st.goalHW;
  final invisible = st.pranks.contains(Prank.invisibleKeeper);
  final keepers = [for (final k in probe.keepers) k.homeX];
  final spinSign = st.pranks.contains(Prank.reverseSpin) ? -1.0 : 1.0; // kartı okudu: telafi eder
  Shot? best;
  var bestScore = -1e9;
  for (var tries = 0; tries < 8; tries++) {
    final tx = gx + (rng.nextDouble() * 2 - 1) * (hw - 0.35);
    // Çoğunlukla köşelere: üst köşe ya da alt köşe.
    final ty = rng.nextDouble() < 0.5 ? 1.7 + rng.nextDouble() * 0.6 : 0.3 + rng.nextDouble() * 0.9;
    final spin = (rng.nextDouble() * 2 - 1) * 30 * spinSign;
    final nx = tx + (rng.nextDouble() * 2 - 1) * sigma;
    final ny = ty + (rng.nextDouble() * 2 - 1) * sigma * 0.6;
    final speed = 22 + rng.nextDouble() * 6;
    final shot = ShotFitter.aimAt(st, Vec3(nx, ny.clamp(0.1, 3.0), st.distance), speed: speed, spin: spin);
    if (!_clearsWall(st, shot)) continue;
    // Kaleciden ne kadar uzak? (Görünmezse bilmez.)
    var score = rng.nextDouble();
    if (!invisible) {
      score = keepers.map((k) => (tx - k).abs()).reduce(math.min);
    }
    if (score > bestScore) {
      bestScore = score;
      best = shot;
    }
    if (score > 1.5) break; // yeterince iyi
  }
  // Hiçbiri barajı aşmadıysa yüksek bir şut dener.
  return best ?? ShotFitter.aimAt(st, Vec3(gx, 2.0, st.distance), speed: 24, spin: 0);
}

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
          final shot = _pickShot(st, probe, rng, lv.sigma);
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
