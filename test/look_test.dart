import 'package:flutter_test/flutter_test.dart';
import 'package:inkick/game/kits.dart';
import 'package:inkick/game/scene3d.dart';

void main() {
  group('Oyuncu kimliği', () {
    test('aynı tohum her zaman aynı kişiyi verir', () {
      final a = Look.person(42, Kit.samples[0]), b = Look.person(42, Kit.samples[0]);
      expect(a.skin, b.skin);
      expect(a.hairStyle, b.hairStyle);
      expect(a.facialHair, b.facialHair);
      expect(a.build, b.build);
      expect(a.eyeScale, b.eyeScale);
    });

    test('bir takımın oyuncuları birbirinden farklıdır', () {
      final people = [for (var i = 0; i < 5; i++) Look.person(1000 + i, Kit.samples[0])];
      String sig(Look l) => '${l.skin}-${l.hair}-${l.hairStyle}-${l.facialHair}-${l.build}';
      expect(people.map(sig).toSet().length, 5, reason: 'beş oyuncu beş ayrı kişi olmalı');
    });
  });
}
