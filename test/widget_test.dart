import 'package:flutter_test/flutter_test.dart';
import 'dart:math' as math;
import 'package:inkick/game/achievements.dart';
import 'package:inkick/physics/tower.dart';
import 'package:inkick/game/sketch.dart';
import 'package:inkick/game/inkick_game.dart';
import 'package:inkick/physics/free_kick.dart';

void main() {
  guideTests();
  towerTests();
  dailyTests();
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
