import 'package:flutter_test/flutter_test.dart';
import 'package:inkick/game/sketch.dart';

void main() {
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
