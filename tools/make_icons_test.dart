// Uygulama simgesi ve açılış görüntüsü üreticisi (geliştirme aracı).
//
// Çalıştırma:  flutter test tools/make_icons_test.dart
// Ardından alfa kanalını temizlemek için:  dart tools/strip_alpha.dart
//
// Simge, oyunun kodla çizilen "top" ve "şimşek" simgelerinden kurulur (hazır resim yok).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkick/ui/glyphs.dart';

const _gold = Color(0xFFFFD23F);

class _IconArt extends StatelessWidget {
  const _IconArt();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 512,
        height: 512,
        child: Stack(children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF4A1F8F), Color(0xFF14123A), Color(0xFF0B1A33)],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0.15, -0.1),
                  radius: 0.75,
                  colors: [Color(0x40FF4DD2), Color(0x00FF4DD2)],
                ),
              ),
            ),
          ),
          Positioned.fill(child: CustomPaint(painter: _TrailPainter())),
          const Positioned(left: 142, top: 78, child: GlyphIcon(Glyph.ball, size: 300)),
          const Positioned(left: 290, top: 285, child: GlyphIcon(Glyph.bolt, size: 200, color: _gold)),
        ]),
      );
}

class _TrailPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final path = Path()
      ..moveTo(28, 486)
      ..cubicTo(60, 340, 120, 330, 214, 282);
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 46
      ..color = const Color(0x55FFD23F)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    c.drawPath(path, glow);
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 30
          ..shader = const LinearGradient(colors: [Color(0x00FFD23F), _gold]).createShader(const Rect.fromLTWH(20, 280, 200, 210)));
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 9
          ..shader = const LinearGradient(colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF)]).createShader(const Rect.fromLTWH(20, 280, 200, 210)));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Açılış görüntüsü: yalnızca top ve şimşek, saydam zemin.
class _LaunchArt extends StatelessWidget {
  const _LaunchArt();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 168,
        height: 185,
        child: Stack(children: [
          const Positioned(left: 4, top: 4, child: GlyphIcon(Glyph.ball, size: 140)),
          const Positioned(left: 86, top: 92, child: GlyphIcon(Glyph.bolt, size: 80, color: _gold)),
        ]),
      );
}

Future<void> _render(WidgetTester tester, Widget art, double logicalW, double logicalH, Map<String, int> outputs, {bool byWidth = true}) async {
  final key = GlobalKey();
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: RepaintBoundary(key: key, child: art)),
  ));
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    for (final e in outputs.entries) {
      final ratio = e.value / (byWidth ? logicalW : logicalH);
      final img = await b.toImage(pixelRatio: ratio);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File(e.key)
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    }
  });
}

void main() {
  testWidgets('simgeler', (tester) async {
    const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    await _render(tester, const _IconArt(), 512, 512, {
      '$ios/Icon-App-20x20@1x.png': 20,
      '$ios/Icon-App-20x20@2x.png': 40,
      '$ios/Icon-App-20x20@3x.png': 60,
      '$ios/Icon-App-29x29@1x.png': 29,
      '$ios/Icon-App-29x29@2x.png': 58,
      '$ios/Icon-App-29x29@3x.png': 87,
      '$ios/Icon-App-40x40@1x.png': 40,
      '$ios/Icon-App-40x40@2x.png': 80,
      '$ios/Icon-App-40x40@3x.png': 120,
      '$ios/Icon-App-60x60@2x.png': 120,
      '$ios/Icon-App-60x60@3x.png': 180,
      '$ios/Icon-App-76x76@1x.png': 76,
      '$ios/Icon-App-76x76@2x.png': 152,
      '$ios/Icon-App-83.5x83.5@2x.png': 167,
      '$ios/Icon-App-1024x1024@1x.png': 1024,
      'web/favicon.png': 32,
      'web/icons/Icon-192.png': 192,
      'web/icons/Icon-512.png': 512,
      'web/icons/Icon-maskable-192.png': 192,
      'web/icons/Icon-maskable-512.png': 512,
      'android/app/src/main/res/mipmap-mdpi/ic_launcher.png': 48,
      'android/app/src/main/res/mipmap-hdpi/ic_launcher.png': 72,
      'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png': 96,
      'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png': 144,
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png': 192,
    });
    const launch = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
    await _render(tester, const _LaunchArt(), 168, 185, {
      '$launch/LaunchImage.png': 168,
      '$launch/LaunchImage@2x.png': 336,
      '$launch/LaunchImage@3x.png': 504,
    });
  });
}
