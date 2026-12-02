import 'package:flutter_test/flutter_test.dart';
import 'package:flame/components.dart' show Vector2;
import 'dart:ui' show Offset;
import 'dart:math' as math;
import 'package:inkick/game/achievements.dart';
import 'package:inkick/physics/tower.dart';
import 'package:inkick/game/sketch.dart';
import 'package:inkick/game/inkick_game.dart';
import 'package:inkick/physics/free_kick.dart';
import 'package:inkick/physics/shot_fitter.dart';
import 'package:inkick/physics/vec3.dart';

void main() {
  guideTests();
  towerTests();
  dailyTests();
  newPrankTests();
  viewTests();
  test('wobble aynı tohumla aynı sonucu verir', () {
    final pts = Sketch.subdivide(Offset.zero, const Offset(100, 0));
    expect(Sketch.wobble(pts, seed: 3), Sketch.wobble(pts, seed: 3));
    expect(Sketch.wobble(pts, seed: 3), isNot(Sketch.wobble(pts, seed: 4)));
  });

  test('wobble noktaları genlik içinde kalır', () {
    final pts = Sketch.subdivide(Offset.zero, const Offset(0, 200));
    final out = Sketch.wobble(pts, seed: 1, amplitude: 2);
    for (var i = 0; i < pts.length; i++) {
      expect((out[i].dx - pts[i].dx).abs(), lessThanOrEqualTo(2));
      expect((out[i].dy - pts[i].dy).abs(), lessThanOrEqualTo(2));
    }
  });

  test('subdivide uçları korur', () {
    final pts = Sketch.subdivide(const Offset(5, 5), const Offset(55, 5));
    expect(pts.first, const Offset(5, 5));
    expect(pts.last, const Offset(55, 5));
    expect(pts.length, 6);
  });
}

void guideTests() {
  test('trol rehberi: her şakanın tanıtım katı vardır ve boss katları şakasızdır', () {
    expect(InkickGame.prankIntro.values.toSet(), Prank.values.toSet());
    for (final f in InkickGame.prankIntro.keys) {
      expect(f % 5, isNot(0), reason: 'kat $f boss katı');
    }
    expect(InkickGame.bossNames.keys, [5, 10, 15, 20, 25]);
  });
}

void towerTests() {
  test('kule: boss katları doğru boss ile kurulur ve şakasızdır', () {
    final rng = math.Random(1);
    expect(Tower.setupFor(5, rng).hasGiraffe, isTrue);
    expect(Tower.setupFor(10, rng).lizardWall, isTrue);
    expect(Tower.setupFor(15, rng).crocKeeper, isTrue);
    expect(Tower.setupFor(20, rng).bearKeeper, isTrue);
    final t = Tower.setupFor(25, rng);
    expect(t.trollKeeper && t.lizardWall, isTrue);
    expect(Tower.setupFor(30, rng).hasGiraffe, isTrue, reason: '30. kat başa döner');
    for (final f in [5, 10, 15, 20, 25]) {
      expect(Tower.setupFor(f, rng).pranks, isEmpty);
    }
  });

  test('kule: şaka seçimi aynı tohumla aynıdır; tanıtım katları tek şaka getirir', () {
    expect(Tower.pranksFor(1), isEmpty);
    expect(Tower.pranksFor(2), isEmpty);
    for (final e in Tower.prankIntro.entries) {
      expect(Tower.pranksFor(e.key), {e.value});
    }
    expect(Tower.pranksFor(23, 5), Tower.pranksFor(23, 5));
    for (var f = 19; f < 80; f++) {
      final p = Tower.pranksFor(f, f);
      expect(p.contains(Prank.giantBall) && p.contains(Prank.miniBall), isFalse);
    }
  });
}

void dailyTests() {
  test('Günün Trolü: aynı gün aynı bölümler, sonuncusu boss, zor şakalar birleşmez', () {
    for (var level = 0; level < Tower.dailyLevels; level++) {
      final a = Tower.dailySetup(20261202, level), b = Tower.dailySetup(20261202, level);
      expect(a.pranks, b.pranks);
      expect(a.ballX, b.ballX);
      expect(a.distance, b.distance);
      if (level == Tower.dailyLevels - 1) {
        expect(a.hasGiraffe || a.lizardWall || a.crocKeeper || a.bearKeeper || a.trollKeeper, isTrue);
      } else {
        expect(a.pranks.length, 2);
        expect(a.pranks.every(Tower.hardPranks.contains), isFalse);
        expect(a.pranks.contains(Prank.giantBall) && a.pranks.contains(Prank.miniBall), isFalse);
      }
    }
    // Farklı günler farklı olur.
    final days = {for (var d = 1; d <= 20; d++) Tower.dailySetup(20261200 + d, 0).pranks.map((p) => p.name).join(',')};
    expect(days.length, greaterThan(5));
  });

  test('Günün anahtarı yyyyMMdd', () {
    expect(Tower.dayKey(DateTime(2026, 12, 2)), 20261202);
    expect(Tower.dayKey(DateTime(2027, 1, 9)), 20270109);
  });

  test('başarılar: kimlikler tek ve her boss\'un başarısı var', () {
    final ids = achievementList.map((a) => a.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final id in bossAchievement.values) {
      expect(ids, contains(id));
    }
  });
}

void newPrankTests() {
  test('yeni şakalar: her biri tanıtım bölümünde tek başına gelir, kurallar bozulmaz', () {
    for (final p in [Prank.wetBall, Prank.tiltCam, Prank.mirrorScreen, Prank.giantWall, Prank.twoBalls]) {
      expect(Tower.prankIntro.values.contains(p), isTrue, reason: p.name);
    }
    // İkinci tur (36+) üç şaka getirir; zor ve görüntü şakaları birleşmez.
    for (var f = 26; f < 120; f++) {
      if (Tower.isBoss(f) || Tower.prankIntro.containsKey(f)) continue;
      for (final seed in [1, 7, 99]) {
        final p = Tower.pranksFor(f, seed);
        expect(p.length, f < 36 ? 2 : 3, reason: 'bölüm $f');
        expect(p.where(Tower.hardPranks.contains).length, lessThanOrEqualTo(1));
        expect(p.where(Tower.viewPranks.contains).length, lessThanOrEqualTo(1));
        expect(p.contains(Prank.giantBall) && p.contains(Prank.miniBall), isFalse);
      }
    }
  });

  test('dev baraj: oyuncular daha uzun ve geniş aralıklı; iki top iki gol ister', () {
    final plain = FreeKickSetup.standard(ballX: -3, wallCount: 4);
    final giant = FreeKickSetup.standard(ballX: -3, wallCount: 4, pranks: {Prank.giantWall});
    expect(plain.wallScale, 1.0);
    expect(giant.wallScale, greaterThan(1.3));
    expect(giant.wallSpacing, greaterThan(plain.wallSpacing));
    final top = (FlightSim s) => s.wall.expand((b) => b.bones).map((b) => b.a.y > b.b.y ? b.a.y : b.b.y).reduce(math.max);
    expect(top(FlightSim(giant)), greaterThan(top(FlightSim(plain)) + 0.5));
    expect(giant.goalsNeeded, 1);
    expect(FreeKickSetup.standard(pranks: {Prank.twoBalls}).goalsNeeded, 2);
  });

  test('ıslak top: falso neredeyse yok ve top daha yavaş', () {
    final plain = FreeKickSetup.standard(ballX: -3);
    final wet = FreeKickSetup.standard(ballX: -3, pranks: {Prank.wetBall});
    final target = Vec3(0, 1.8, plain.distance);
    final a = ShotFitter.aimAt(plain, target, speed: 25, spin: 40);
    final b = ShotFitter.aimAt(wet, target, speed: 25, spin: 40);
    expect(b.sideSpin.abs(), lessThan(a.sideSpin.abs() * 0.5));
    expect(b.velocity.length, lessThan(a.velocity.length));
  });
}

void viewTests() {
  test('ayna ve yatık kamera: görünen konum ile dokunuş birbirinin tersidir', () {
    for (final p in [Prank.mirrorScreen, Prank.tiltCam]) {
      final g = InkickGame();
      g.onGameResize(Vector2(390, 844));
      g.menuOpen = false;
      g.setup = FreeKickSetup.standard(pranks: {p});
      for (final o in const [Offset(10, 20), Offset(195, 422), Offset(380, 800), Offset(100, 650)]) {
        final seen = g.viewed(o);
        expect((g.unview(seen) - o).distance, lessThan(1e-6), reason: p.name);
        if (p == Prank.mirrorScreen) expect(seen.dx, closeTo(390 - o.dx, 1e-6));
      }
    }
    final plain = InkickGame()..onGameResize(Vector2(390, 844));
    expect(plain.viewed(const Offset(50, 60)), const Offset(50, 60));
  });
}
