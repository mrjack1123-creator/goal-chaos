import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:inkick/physics/ball.dart';
import 'package:inkick/physics/body.dart';
import 'package:inkick/physics/camera.dart';
import 'package:inkick/physics/free_kick.dart';
import 'package:inkick/physics/keeper.dart';
import 'package:inkick/physics/kicker.dart';
import 'package:inkick/physics/shot_fitter.dart';
import 'package:inkick/physics/vec3.dart';

BallState fly(Shot shot, double seconds, {Vec3 wind = Vec3.zero}) {
  var s = BallState(
    pos: const Vec3(0, 0.11, 0),
    vel: shot.velocity,
    spin: Vec3(0, shot.sideSpin, 0),
  );
  for (var t = 0.0; t < seconds; t += 1 / 120) {
    s = BallPhysics.step(s, 1 / 120, wind: wind);
  }
  return s;
}

void main() {
  group('Top fiziği', () {
    test('falsosuz ve rüzgârsız top yana sapmaz', () {
      final s = fly(const Shot(Vec3(0, 6, 25), 0), 0.8);
      expect(s.pos.x.abs(), lessThan(1e-9));
    });

    test('artı yan falso topu sağa, eksi sola döndürür', () {
      final right = fly(const Shot(Vec3(0, 6, 25), 50), 0.8);
      final left = fly(const Shot(Vec3(0, 6, 25), -50), 0.8);
      expect(right.pos.x, greaterThan(1.5));
      expect(left.pos.x, lessThan(-1.5));
    });

    test('hava direnci topu yavaşlatır', () {
      final s = fly(const Shot(Vec3(0, 0, 30), 0), 0.5);
      expect(Vec3(s.vel.x, 0, s.vel.z).length, lessThan(30));
    });

    test('yandan esen rüzgâr topu iter', () {
      final s = fly(const Shot(Vec3(0, 6, 25), 0), 0.8,
          wind: const Vec3(5, 0, 0));
      expect(s.pos.x, greaterThan(0.1));
    });
  });

  group('Çizgiden vuruşa', () {
    final setup = FreeKickSetup.standard(wallCount: 0);
    final camera = Camera.forSetup(setup, 390, 844);
    final fitter = ShotFitter(setup, camera);

    Vec3 endOf(Shot s) => ShotFitter.trajectory(setup, s).last;

    List<Offset> curvedStroke(Offset from, Offset to, double bulgePx) => [
          for (var i = 0; i <= 30; i++)
            Offset.lerp(from, to, i / 30)! +
                Offset(bulgePx * math.sin(i / 30 * math.pi), 0),
        ];

    test('top çizginin bittiği yere gider', () {
      final from = camera.project(setup.ballStart);
      const goalPoint = Vec3(-2.8, 1.9, 22);
      final to = camera.project(goalPoint);
      final shot = fitter.fit(curvedStroke(from, to, 90))!;
      expect((endOf(shot) - goalPoint).length, lessThan(0.3));
    });

    test('en yüksek falsoda da top çizginin ucuna gider', () {
      for (final setup in [
        FreeKickSetup.standard(),
        FreeKickSetup.standard(ballX: 5, distance: 26),
        FreeKickSetup.standard(ballX: -6, distance: 18),
      ]) {
        final cam = Camera.forSetup(setup, 375, 812);
        final f = ShotFitter(setup, cam);
        final from = cam.project(setup.ballStart);
        for (final goalPoint in const [Vec3(-3.2, 2.1, 0), Vec3(3.2, 2.1, 0)]) {
          final gp = Vec3(goalPoint.x, goalPoint.y, setup.distance);
          for (final b in const [-160.0, 160.0]) {
            final shot = f.fit(curvedStroke(from, cam.project(gp), b))!;
            final end = ShotFitter.trajectory(setup, shot).last;
            expect((end - gp).length, lessThan(0.15),
                reason: 'top ${setup.ballX}, hedef $gp, şişme $b → $end');
          }
        }
      }
    });

    test('sağa şişen çizgi sola döndüren falso verir (ve tersi)', () {
      final from = camera.project(setup.ballStart);
      final to = camera.project(const Vec3(0, 1.5, 22));
      expect(fitter.fit(curvedStroke(from, to, 80))!.sideSpin, lessThan(-20));
      expect(fitter.fit(curvedStroke(from, to, -80))!.sideSpin, greaterThan(20));
      expect(fitter.fit(curvedStroke(from, to, 0))!.sideSpin.abs(), lessThan(1));
    });

    test('falsolu vuruş yolda gerçekten yana açılır', () {
      final from = camera.project(setup.ballStart);
      final to = camera.project(const Vec3(0, 1.5, 22));
      final shot = fitter.fit(curvedStroke(from, to, 100))!;
      final traj = ShotFitter.trajectory(setup, shot);
      final mid = traj[traj.length ~/ 2];
      // Topun yolu, başlangıç–bitiş doğrusundan (kirişten) sağa açılmalı.
      final chordX = traj.first.x + (traj.last.x - traj.first.x) * mid.z / traj.last.z;
      expect(mid.x - chordX, greaterThan(0.8), reason: "orta nokta: $mid");
    });

    test('aşağı doğru çizgi vuruş sayılmaz', () {
      final from = camera.project(setup.ballStart);
      expect(fitter.fit(curvedStroke(from, from.translate(0, 120), 0)), isNull);
    });

    test('çok kısa çizgi vuruş sayılmaz', () {
      final p = camera.project(setup.ballStart);
      expect(fitter.fit([p, p.translate(5, -5)]), isNull);
    });

    test('aimAt hedefe yakın vurur', () {
      const target = Vec3(2.5, 1.5, 22);
      final end = endOf(ShotFitter.aimAt(setup, target));
      expect((end - target).length, lessThan(0.1));
    });
  });

  group('Şutçu', () {
    // Görsel yön hataları burada yakalanır: şutçu kaleye bakmalı, kaleye doğru vurmalı.
    test('şutçu kaleye bakar ve kaleye doğru vurur', () {
      final setup = FreeKickSetup.standard();
      final cam = Camera.forSetup(setup, 390, 844);
      final fwd = Vec3(cam.sinYaw, 0, cam.cosYaw);
      final k = Kicker(
          ball: Vec3(setup.ballX, 0, 0), right: Vec3(cam.cosYaw, 0, -cam.sinYaw), forward: fwd);
      final b = k.body.bones;
      final eye = b.firstWhere((x) => x.part == Part.eye).a;
      expect((eye - b[2].a).normalized.dot(fwd), greaterThan(0.7), reason: 'yüz kaleye bakmalı');
      expect((b[11].b - b[11].a).normalized.dot(fwd), greaterThan(0.8), reason: 'ayak ucu kaleye');
      // Çizimin kullandığı yüz ekseni de gözlerle aynı yöne bakmalı.
      expect(faceOf(b).dot((eye - b[2].a).normalized), greaterThan(0.7), reason: 'yüz ekseni');
      expect(faceOf(b).dot(fwd), greaterThan(0.8), reason: 'yüz ekseni kaleye');
      k.startRun();
      Vec3? before;
      var t = 0.0;
      while (t < Kicker.runTime + 0.01) {
        if (t > Kicker.runTime - 0.06 && before == null) before = k.body.bones[11].b;
        if (k.advance(1 / 120, t)) break;
        t += 1 / 120;
      }
      final swing = k.body.bones[11].b - before!;
      expect(Vec3(swing.x, 0, swing.z).normalized.dot(fwd), greaterThan(0.5),
          reason: 'vuran ayak kaleye doğru gitmeli');
    });
  });

  group('Uçuş ve sonuç', () {
    Outcome run(FreeKickSetup setup, Shot shot) {
      final sim = FlightSim(setup, shot)..advance(5);
      return sim.outcome!;
    }

    test('alçak top baraja çarpar', () {
      final setup = FreeKickSetup.standard(ballX: 0);
      final shot = Shot(Vec3(setup.wallX * 0.2, 3, 20), 0);
      expect(run(setup, shot), Outcome.wall);
    });

    test('üst köşeye (doksana) giden top kaleciyi geçer', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(3.3, 2.1, 22));
      final sim = FlightSim(setup, shot)..advance(4);
      expect(sim.outcome, Outcome.goal);
      expect(sim.topCorner, isTrue);
    });

    test('ilk sahne: barajın sağından dolanan falsolu vuruş', () {
      // Tarayıcıda elle denenen çizginin aynısı (375×812 ekran).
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
    });

    test('ortaya giden yavaş top kurtarılır', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(0.3, 1.0, 22), speed: 20);
      expect(run(setup, shot), Outcome.saved);
    });

    test('kurtarılan her top kalecinin vücuduna gerçekten değmiştir', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      var saves = 0, goals = 0;
      for (var x = -3.4; x <= 3.4; x += 0.85) {
        for (var y = 0.3; y <= 2.3; y += 0.5) {
          final shot = ShotFitter.aimAt(setup, Vec3(x, y, 22), speed: 24);
          final sim = FlightSim(setup, shot);
          var closest = double.infinity;
          while (sim.outcome == null && sim.flightTime < 5) {
            sim.advance(1 / 480);
            for (final b in sim.keeper.body.bones) {
              final c = sphereVsBone(sim.ball.pos, 0.11 + 0.02, b);
              if (c != null) closest = 0;
            }
          }
          if (sim.outcome == Outcome.saved) {
            saves++;
            expect(closest, 0, reason: 'hedef ($x, $y) temassız kurtarıldı');
          }
          if (sim.outcome == Outcome.goal) goals++;
        }
      }
      // Kaleci ne her şeyi kurtarmalı ne de hiçbir şeyi.
      expect(saves, greaterThan(3));
      expect(goals, greaterThan(5));
    });

    test('uçan kalecinin üstünden aşan top gol olur', () {
      // Kaleci sola uçar; top onun eli yetişmeyecek kadar yüksekten köşeye gider.
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(-3.2, 2.2, 22), speed: 26);
      final sim = FlightSim(setup, shot)..advance(5);
      expect(sim.outcome, Outcome.goal);
      expect(sim.keeper.diving, isTrue);
    });

    test('yavaş ortaya gelen topu kaleci iki eliyle tutar', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(0.2, 1.3, 22), speed: 17);
      final sim = FlightSim(setup, shot)..advance(3);
      expect(sim.outcome, Outcome.saved);
      expect(sim.caught, isTrue);
      // Top kalecinin ellerinde: iki elin arasında.
      final hands = sim.keeper.holdPoint;
      expect((sim.ball.pos - hands).length, lessThan(0.05));
    });

    test('çok sert top tutulamaz, çelinir', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(0.9, 1.2, 22), speed: 36);
      final sim = FlightSim(setup, shot)..advance(4);
      if (sim.firstTouch == Touch.keeper) expect(sim.caught, isFalse);
    });

    test('direğe giden top direğe çarpar ve kaydedilir', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(3.72, 1.4, 22), speed: 27);
      final sim = FlightSim(setup, shot)..advance(4);
      expect(sim.postHits, isNotEmpty);
      expect(sim.postHits.first.post, 1);
      expect(sim.outcome, anyOf(Outcome.post, Outcome.goal, Outcome.saved));
    });

    test('üst direğe giden top üst direğe çarpar', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(-3.0, 2.48, 22), speed: 27);
      final sim = FlightSim(setup, shot)..advance(4);
      expect(sim.postHits.any((h) => h.crossbar), isTrue);
    });

    test('kaleci açıyı kapatır: top soldaysa sola, baraj varsa uzak direğe kayar', () {
      final left = Keeper.bisectorX(-6, 20, 3.66, 19.55);
      expect(left, lessThan(-0.3));
      final withWall = Keeper.bisectorX(-6, 20, 3.66, 19.55, wall: true);
      expect(withWall, greaterThan(left));
      expect(Keeper.bisectorX(0, 20, 3.66, 19.55).abs(), lessThan(1e-9));
    });

    test('şutçu topa koşu süresinin sonunda bir kez değer', () {
      final k = Kicker(ball: Vec3.zero, right: const Vec3(1, 0, 0), forward: const Vec3(0, 0, 1));
      k.startRun();
      var contacts = 0;
      var t = 0.0, at = -1.0;
      while (t < 1.5) {
        if (k.advance(1 / 120, t)) {
          contacts++;
          at = t;
        }
        t += 1 / 120;
      }
      expect(contacts, 1);
      expect(at, closeTo(Kicker.runTime, 0.02));
    });

    test('zürafa boynu barajın üstünden aşan topu keser', () {
      final normal = FreeKickSetup.standard(ballX: 0, wallCount: 4, wallJumps: false);
      final boss =
          FreeKickSetup.standard(ballX: 0, wallCount: 4, giraffe: true, wallJumps: false);
      final gx = boss.giraffeNeckX;
      // Zürafanın tam üstünden, baraj boyunu (1.85 m) aşacak kadar yüksek top.
      final target = Vec3(gx * 22 / FreeKickSetup.wallDistance, 2.2, 22);
      final shot = ShotFitter.aimAt(normal, target);
      final atWall = FlightSim(normal, shot)..advance(0.6);
      expect(atWall.firstTouch, Touch.none);
      expect(run(boss, shot), Outcome.wall);
    });

    test('ayı kaleci iri (~2,5 m) ve insandan geniş; ama geç tepki verir', () {
      double top(List<Bone> b) =>
          b.where((x) => !x.cosmetic).map((x) => math.max(x.a.y + x.r, x.b.y + x.rb)).reduce(math.max);
      double width(List<Bone> b) =>
          b.where((x) => !x.cosmetic).map((x) => math.max(x.a.x.abs() + x.r, x.b.x.abs() + x.rb)).reduce(math.max);
      final human = Keeper(skill: const KeeperSkill(), homeX: 0, z: 21.5);
      final bear = Keeper(skill: FreeKickSetup.bearSkill, homeX: 0, z: 21.5, shape: BodyShape.bear);
      human.idle(0, 1 / 60);
      bear.idle(0, 1 / 60);
      expect(top(bear.body.bones), inInclusiveRange(2.3, 2.6));
      expect(width(bear.body.bones), greaterThan(width(human.body.bones) * 1.2));
      expect(FreeKickSetup.bearSkill.reaction, greaterThan(const KeeperSkill().reaction));
      // Ayılı frikik: kaleci ayı vücuduyla kurulur.
      final sim = FlightSim(FreeKickSetup.standard(bear: true));
      expect(sim.keeper.shape, BodyShape.bear);
    });

    test('timsah kaleci yerden giden topu keser, doksanlar açıktır', () {
      final croc = FreeKickSetup.standard(ballX: 0, wallCount: 0, croc: true);
      expect(FlightSim(croc).keeper, isA<CrocKeeper>());
      var lowSaved = 0, highGoals = 0;
      for (final x in [-2.5, -1.5, 1.5, 2.5]) {
        // Yerden, köşeye doğru sert vuruş: timsah kayar ve keser.
        final low = ShotFitter.aimAt(croc, Vec3(x, 0.3, 22));
        if (run(croc, low) != Outcome.goal) lowSaved++;
        // Üst köşe (doksan): timsah yetişemez.
        final high = ShotFitter.aimAt(croc, Vec3(x.sign * 3.3, 2.15, 22));
        if (run(croc, high) == Outcome.goal) highGoals++;
      }
      expect(lowSaved, greaterThanOrEqualTo(3));
      expect(highGoals, greaterThanOrEqualTo(3));
    });

    test('kertenkele barajı üstten aşırtmayı keser, yerden giden top altından geçer', () {
      final normal = FreeKickSetup.standard(ballX: 0, wallCount: 4);
      final liz = FreeKickSetup.standard(ballX: 0, wallCount: 4, lizards: true);
      final wx = liz.wallPlayerX(1) * 22 / FreeKickSetup.wallDistance; // bir kertenkelenin tam hizası
      // Normal barajın üstünden aşan (baraj hizasında ~2,4 m) top: kertenkeleler zıplayıp keser.
      final lob = ShotFitter.aimAt(normal, Vec3(wx, 2.0, 22));
      expect((FlightSim(normal, lob)..advance(0.9)).firstTouch, isNot(Touch.wall));
      expect((FlightSim(liz, lob)..advance(0.9)).firstTouch, Touch.wall);
      // Yerden sert vuruş: insan barajına çarpar, zıplayan kertenkelelerin altından geçer.
      final low = ShotFitter.aimAt(normal, Vec3(wx, 0.12, 22), speed: 34);
      expect((FlightSim(normal, low)..advance(0.9)).firstTouch, Touch.wall);
      expect((FlightSim(liz, low)..advance(0.9)).firstTouch, isNot(Touch.wall));
    });

    test('trol kaleci üste yetişir ama alt köşelere eğilemez', () {
      final troll = FreeKickSetup.standard(ballX: 0, wallCount: 0, troll: true);
      final k = FlightSim(troll).keeper..idle(0, 1 / 60);
      final top = k.body.bones.where((b) => !b.cosmetic).map((b) => math.max(b.a.y + b.r, b.b.y + b.rb));
      expect(top.reduce(math.max), inInclusiveRange(2.6, 3.0));
      var lowGoals = 0, highSaved = 0;
      for (final x in [-3.0, -2.6, 2.6, 3.0]) {
        // Alt köşe: trol yere eğilemez.
        if (run(troll, ShotFitter.aimAt(troll, Vec3(x, 0.25, 22))) == Outcome.goal) lowGoals++;
      }
      for (final x in [-1.6, -1.0, 1.0, 1.6]) {
        // Üst direğe yakın, ona yakın top: dev boyuyla yetişir.
        if (run(troll, ShotFitter.aimAt(troll, Vec3(x, 2.2, 22))) != Outcome.goal) highSaved++;
      }
      expect(lowGoals, greaterThanOrEqualTo(3));
      expect(highSaved, greaterThanOrEqualTo(3));
    });

    test('trol şakaları: fırtına topu savurur, buzda top zıplamaz, baraj ışınlanır', () {
      final calm = FreeKickSetup.standard(ballX: -2, wallCount: 0);
      final shot = ShotFitter.aimAt(calm, const Vec3(0, 1.5, 22));
      Vec3 at(FreeKickSetup s, Shot sh, double t) => (FlightSim(s, sh)..advance(t)).ball.pos;
      // Fırtına: aynı vuruş, kale hizasında en az 30 cm başka yere gider.
      final storm = FreeKickSetup.standard(ballX: -2, wallCount: 0, pranks: {Prank.storm});
      expect((at(storm, shot, 0.8).x - at(calm, shot, 0.8).x).abs(), greaterThan(0.3));
      // Buz: yere sertçe inen top neredeyse hiç zıplamaz.
      final down = Shot(const Vec3(0, -3, 12), 0);
      final ice = FreeKickSetup.standard(ballX: -2, wallCount: 0, pranks: {Prank.ice});
      double peakAfterBounce(FreeKickSetup s) {
        final sim = FlightSim(s, down);
        var peak = 0.0;
        for (var i = 0; i < 60; i++) {
          sim.advance(1 / 120);
          if (i > 12) peak = math.max(peak, sim.ball.pos.y);
        }
        return peak;
      }

      expect(peakAfterBounce(ice), lessThan(peakAfterBounce(calm) * 0.5));
      // Işınlanan baraj: vuruştan sonra baraj ortası top–kale çizgisinin öbür yanına geçer.
      final tp = FreeKickSetup.standard(ballX: -3, wallCount: 4, pranks: {Prank.teleportWall});
      final sim = FlightSim(tp, shot)..advance(0.2);
      final mid = tp.ballX * (1 - FreeKickSetup.wallDistance / tp.distance);
      final wallMidNow = sim.wall.map((b) => b.bones[0].a.x).reduce((a, b) => a + b) / tp.wallCount;
      expect((tp.wallX - mid).sign, isNot((wallMidNow - mid).sign));
    });

    test('ikiz kaleci: iki kaleci ayrı yerde durur, ikisi de topu kurtarabilir', () {
      final twin = FreeKickSetup.standard(ballX: 0, wallCount: 0, pranks: {Prank.twinKeeper});
      final sim = FlightSim(twin);
      expect(sim.twin, isNotNull);
      expect((sim.twin!.homeX - sim.keeper.homeX).abs(), greaterThan(2.0));
      expect(FlightSim(FreeKickSetup.standard(ballX: 0, wallCount: 0)).twin, isNull);
      // Her kalecinin tam önüne, göğüs hizasında giden top kurtarılır.
      for (final k in [sim.keeper, sim.twin!]) {
        final shot = ShotFitter.aimAt(twin, Vec3(k.homeX, 1.2, 22), speed: 22);
        expect(run(twin, shot), isNot(Outcome.goal), reason: 'x=${k.homeX}');
      }
    });

    test('kayan kale: direkler ve kaleci yeni yere gider, gol çizgisi kayar', () {
      final base = FreeKickSetup.standard(ballX: 0, wallCount: 0, pranks: {Prank.slidingGoal});
      for (final gx in [-3.0, 3.0]) {
        final st = base.withGoalX(gx);
        final sim = FlightSim(st);
        expect(sim.posts[0].a.x, closeTo(gx - FreeKickSetup.goalHalfWidth, 1e-9));
        expect(sim.posts[1].a.x, closeTo(gx + FreeKickSetup.goalHalfWidth, 1e-9));
        expect((sim.keeper.homeX - gx).abs(), lessThan(2.0));
        // Kalenin yeni köşesine (eski kalenin dışı) atılan top gol; eski kalenin ortası (artık dışarı) gol değil.
        final inside = ShotFitter.aimAt(st, Vec3(gx + (gx > 0 ? 3.0 : -3.0), 0.6, 22), speed: 26);
        expect(run(st, inside), Outcome.goal, reason: 'gx=$gx içeri');
        final old = ShotFitter.aimAt(st, Vec3(-gx, 1.0, 22), speed: 26);
        expect(run(st, old), isNot(Outcome.goal), reason: 'gx=$gx eski yer');
      }
    });

    test('daralan kale: direkler içeri girer, dar kalenin dışına giden gol olmaz', () {
      final narrow = FreeKickSetup.standard(ballX: 0, wallCount: 0, pranks: {Prank.narrowGoal});
      final sim = FlightSim(narrow);
      expect(sim.posts[1].a.x, closeTo(FreeKickSetup.narrowHalfWidth, 1e-9));
      // Normal kalede gol olan köşe (x=3) dar kalenin dışında kalır.
      final wide = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      expect(run(wide, ShotFitter.aimAt(wide, const Vec3(3.0, 0.6, 22), speed: 26)), Outcome.goal);
      expect(run(narrow, ShotFitter.aimAt(narrow, const Vec3(3.0, 0.6, 22), speed: 26)), isNot(Outcome.goal));
    });

    test('lastik direk topu çok daha sert geri fırlatır', () {
      double rebound(Set<Prank> pr) {
        final st = FreeKickSetup.standard(ballX: 0, wallCount: 0, pranks: pr);
        final sim = FlightSim(st, ShotFitter.aimAt(st, const Vec3(-3.66, 1.0, 22), speed: 24));
        for (var i = 0; i < 4000 && sim.postHits.isEmpty; i++) {
          sim.advance(FlightSim.dt);
        }
        return sim.postHits.isEmpty ? -1 : sim.ball.vel.length;
      }

      final normal = rebound({}), rubber = rebound({Prank.rubberPosts});
      expect(normal, greaterThan(0), reason: 'direğe çarpmadı');
      expect(rubber, greaterThan(normal * 1.5));
    });

    test('balonlar: dört balon var, topa değen patlar ve topu yavaşlatır', () {
      final st = FreeKickSetup.standard(ballX: 0, wallCount: 0, pranks: {Prank.balloons});
      final sim = FlightSim(st);
      expect(sim.balloons.length, 4);
      expect(FlightSim(FreeKickSetup.standard(ballX: 0, wallCount: 0)).balloons, isEmpty);
      // Bir balonun tam üstüne giden top onu patlatır.
      final b = sim.balloons.first;
      final shot = ShotFitter.aimAt(st, b.home, speed: 30);
      final run1 = FlightSim(st, shot)..advance(4);
      expect(run1.balloonPops, isNotEmpty);
      expect(run1.balloons.any((x) => x.popped), isTrue);
    });

    test('dev ve mini top: yarıçap ve başlangıç yüksekliği değişir', () {
      final big = FreeKickSetup.standard(ballX: 0, wallCount: 0, pranks: {Prank.giantBall});
      final mini = FreeKickSetup.standard(ballX: 0, wallCount: 0, pranks: {Prank.miniBall});
      final normal = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      expect(big.ballRadius, greaterThan(normal.ballRadius * 1.4));
      expect(mini.ballRadius, lessThan(normal.ballRadius * 0.85));
      expect(big.ballStart.y, closeTo(big.ballRadius, 1e-9));
      // Dev top kalede yine gol olabilir (çizgiyi tamamen geçince).
      expect(run(big, ShotFitter.aimAt(big, const Vec3(3.1, 2.0, 22), speed: 26)), Outcome.goal);
    });

    test('adrenalinli vuruş daha hızlıdır ve yine çizginin ucuna gider', () {
      final setup = FreeKickSetup.standard(wallCount: 0);
      final cam = Camera.forSetup(setup, 375, 812);
      final f = ShotFitter(setup, cam);
      final from = cam.project(setup.ballStart);
      const goalPoint = Vec3(2.8, 1.6, 22);
      final stroke = [
        for (var i = 0; i <= 30; i++)
          Offset.lerp(from, cam.project(goalPoint), i / 30)! +
              Offset(60 * math.sin(i / 30 * math.pi), 0),
      ];
      final normal = f.fit(stroke)!, power = f.fit(stroke, power: true)!;
      expect(power.speed, greaterThan(normal.speed * 1.25));
      final end = ShotFitter.trajectory(setup, power).last;
      expect((end - goalPoint).length, lessThan(0.15));
    });

    test('kalenin dışına giden top kaçar', () {
      final setup = FreeKickSetup.standard(ballX: 0, wallCount: 0);
      final shot = ShotFitter.aimAt(setup, const Vec3(6, 1.0, 22));
      expect(run(setup, shot), Outcome.miss);
    });
  });
}
