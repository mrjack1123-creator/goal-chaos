// iOS uygulama simgelerinden alfa (saydamlık) kanalını kaldırır: App Store saydam simgeyi reddeder.
// Çalıştırma:  dart tools/strip_alpha.dart   (önce: flutter test tools/make_icons_test.dart)
import 'dart:io';

import 'package:image/image.dart' as img;

void main() {
  final dir = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
  var n = 0;
  for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
    final src = img.decodePng(f.readAsBytesSync());
    if (src == null) continue;
    // Zemin zaten dolu; yine de koyu bir zemine düzleştirip 3 kanala çeviririz.
    final flat = img.Image(width: src.width, height: src.height, numChannels: 3);
    img.fill(flat, color: img.ColorRgb8(11, 26, 51));
    img.compositeImage(flat, src);
    f.writeAsBytesSync(img.encodePng(flat));
    n++;
  }
  stdout.writeln('$n simge alfasız yazıldı');
}
