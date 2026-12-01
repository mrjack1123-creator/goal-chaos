import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'game/inkick_game.dart';
import 'ui/loading_screen.dart';
import 'ui/menu.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Yalnızca dikey, tam ekran (durum çubuğu gizli).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const InkickApp());
}

class InkickApp extends StatefulWidget {
  const InkickApp({super.key});

  @override
  State<InkickApp> createState() => _InkickAppState();
}

class _InkickAppState extends State<InkickApp> {
  final _game = InkickGame();

  @override
  Widget build(BuildContext context) {
    // Oyun dikey telefon ekranı için tasarlandı. Geniş pencerede (bilgisayar tarayıcısı)
    // ortada telefon oranlı bir alanda çizilir: hem doğru görünür hem de çizilecek piksel
    // ~3 kat azalır (1920×955 pencerede saniyede 10 kare yerine çok daha akıcı).
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF0B1A33),
        child: Center(
          child: LayoutBuilder(builder: (context, c) {
            const maxAspect = 0.62; // genişlik / yükseklik: en çok bu kadar geniş
            final w = c.maxWidth > c.maxHeight * maxAspect ? c.maxHeight * maxAspect : c.maxWidth;
            return ClipRect(child: SizedBox(
              width: w,
              height: c.maxHeight,
              child: GameWidget(
                game: _game,
                loadingBuilder: (context) => const LoadingScreen(),
                overlayBuilderMap: {
                  'menu': (context, InkickGame g) => MainMenu(game: g),
                  'pause': (context, InkickGame g) => PauseButton(game: g),
                },
                initialActiveOverlays: const ['menu'],
              ),
            ));
          }),
        ),
      ),
    );
  }
}
