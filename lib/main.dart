import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'game/inkick_game.dart';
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
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GameWidget(
        game: _game,
        overlayBuilderMap: {
          'menu': (context, InkickGame g) => MainMenu(game: g),
          'pause': (context, InkickGame g) => PauseButton(game: g),
        },
        initialActiveOverlays: const ['pause', 'menu'],
      ),
    );
  }
}
