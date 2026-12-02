import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'dev/tur.dart';
import 'game/inkick_game.dart';
import 'ui/loading_screen.dart';
import 'ui/menu.dart';
import 'ui/menu_art.dart';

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

  /// Geliştirme: `?tur=1&boy=390x844` ekran turunu başlatır (lib/dev/tur.dart).
  late final bool _tour = kIsWeb && Uri.base.queryParameters['tur'] == '1';

  @override
  void initState() {
    super.initState();
    if (_tour) {
      Tour.size = Uri.base.queryParameters['boy'] ?? '390x844';
      WidgetsBinding.instance.addPostFrameCallback((_) => Tour.run(_game));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Oyun dikey telefon ekranı için tasarlandı. Geniş pencerede (bilgisayar tarayıcısı)
    // ortada telefon oranlı bir alanda çizilir: hem doğru görünür hem de çizilecek piksel
    // ~3 kat azalır. Yanlar koyu degrade ve kayan ışıklarla doldurulur (düz renk değil).
    final app = LayoutBuilder(builder: (context, c) {
        const maxAspect = 0.62; // genişlik / yükseklik: en çok bu kadar geniş
        final w = c.maxWidth > c.maxHeight * maxAspect ? c.maxHeight * maxAspect : c.maxWidth;
        final sides = c.maxWidth > w + 40;
        return Stack(children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0B1A33), Color(0xFF123D2A)],
                ),
              ),
            ),
          ),
          if (sides) const Positioned.fill(child: MenuBackdrop()),
          Center(
            child: ClipRect(
              child: SizedBox(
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
              ),
            ),
          ),
        ]);
      });
    if (!_tour) return Directionality(textDirection: TextDirection.ltr, child: app);
    // Ekran turu: pencere ne olursa olsun sabit telefon boyunda çizilir ve o boyda görüntü alınır.
    final parts = Tour.size.split('x');
    final bw = double.tryParse(parts[0]) ?? 390, bh = double.tryParse(parts.length > 1 ? parts[1] : '') ?? 844;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: Center(
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(width: bw, height: bh, child: RepaintBoundary(key: Tour.key, child: app)),
          ),
        ),
      ),
    );
  }
}
