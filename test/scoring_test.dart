import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:inkick/game/scoring.dart';
import 'package:inkick/physics/camera.dart';
import 'package:inkick/physics/free_kick.dart';
import 'package:inkick/physics/shot_fitter.dart';
import 'package:inkick/physics/vec3.dart';

void main() {
  group('Puan ve seri', () {
    test('seri çarpanı ×1’den başlar, ×3’te durur', () {
      expect(Scoring.multiplierFor(1), 1);
      expect(Scoring.multiplierFor(2), 1.5);
      expect(Scoring.multiplierFor(3), 2);
      expect(Scoring.multiplierFor(9), 3);
    });

    test('seri adları sırayla büyür', () {
      expect(ShotReport.tierName(1), 'WARMING UP!');
      expect(ShotReport.tierName(3), 'HAT-TRICK!');
      expect(ShotReport.tierName(7), 'LEGENDARY!');
    });

    test('doksan golü: gol + doksan, seriyle çarpılır', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(3.3, 2.1, 22));
      final sim = FlightSim(setup, shot)..advance(4);
      expect(sim.outcome, Outcome.goal);
      final r = Scoring.goalReport(sim: sim, shot: shot, streak: 2);
      final labels = r.items.map((i) => i.label).toList();
      expect(labels, containsAll(['Goal', 'Top corner']));
      expect(labels, isNot(contains('Curve'))); // falsosuz vuruş
      expect(r.base, Scoring.goal + Scoring.topCorner);
      expect(r.total, ((Scoring.goal + Scoring.topCorner) * 1.5).round());
    });

    test('barajın yanından falsolu gol: falso ve baraj bonusu alır', () {
      // Fizik testlerindeki "ilk sahne": barajın sağından dolanan gol.
      final setup = FreeKickSetup.standard();
      final cam = Camera.forSetup(setup, 375, 812);
      final stroke = [
        for (var i = 0; i <= 40; i++)
          Offset(
            187 + (75 - 187) * i / 40 + 120 * math.sin(i / 40 * math.pi),
            650 + (180 - 650) * i / 40,
          ),
      ];
      final shot = ShotFitter(setup, cam).fit(stroke)!;
      final sim = FlightSim(setup, shot)..advance(4);
      expect(sim.outcome, Outcome.goal);
      final r = Scoring.goalReport(sim: sim, shot: shot, streak: 1);
      final labels = r.items.map((i) => i.label).toList();
      expect(labels, contains('Curve'));
      expect(labels.any((l) => l.endsWith('the wall')), isTrue);
    });

    test('coşku kazancı sınırlıdır', () {
      expect(Scoring.hypeGain(0), 0);
      expect(Scoring.hypeGain(110), closeTo(0.1, 1e-9));
      expect(Scoring.hypeGain(100000), 0.6);
    });
  });
}
