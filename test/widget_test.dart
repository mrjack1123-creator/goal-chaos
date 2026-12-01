import 'package:flutter_test/flutter_test.dart';
import 'package:inkick/game/sketch.dart';
import 'package:inkick/game/inkick_game.dart';
import 'package:inkick/physics/free_kick.dart';

void main() {
  guideTests();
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
