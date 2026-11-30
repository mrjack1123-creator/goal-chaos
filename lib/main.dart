import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'game/inkick_game.dart';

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
      child: GameWidget(game: _game),
    );
  }
}
