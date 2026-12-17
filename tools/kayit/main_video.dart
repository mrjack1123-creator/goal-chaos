// Tanıtım videosu kaydı (geliştirme aracı; uygulamaya girmez).
// Gerçek oyunu sabit adımla oynatır, her kareyi tools/serve.dart'a PNG olarak gönderir.
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import 'dart:html' as html;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:inkick/game/inkick_game.dart';
import 'package:inkick/game/sound.dart';
import 'package:inkick/physics/ball.dart';
import 'package:inkick/physics/free_kick.dart';
import 'package:inkick/physics/shot_fitter.dart';
import 'package:inkick/physics/vec3.dart';
import 'package:inkick/ui/loading_screen.dart';
import 'package:inkick/ui/menu.dart';

const w = 440.0, h = 956.0, ratio = 2.0, dt = 1 / 30;
final key = GlobalKey();
final finger = ValueNotifier<Offset?>(null);
final game = InkickGame();
final events = <List<Object>>[];
final rng = math.Random(7);
int frame = 0;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Sound.enabled = false;
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: FittedBox(
        child: SizedBox(
          width: w,
          height: h,
          child: RepaintBoundary(
            key: key,
            child: Stack(children: [
              GameWidget(
                game: game,
                loadingBuilder: (_) => LoadingScreen(failed: game.loadFailed, onRetry: game.retryLoad),
                overlayBuilderMap: {
                  'menu': (_, InkickGame g) => MainMenu(game: g),
                  'pause': (_, InkickGame g) => PauseButton(game: g),
                },
                initialActiveOverlays: const ['menu'],
              ),
              // Dokunma işareti: ekran kaydındaki "dokunuşları göster" gibi yarı saydam daire.
              ValueListenableBuilder<Offset?>(
                valueListenable: finger,
                builder: (_, p, __) => p == null
                    ? const SizedBox()
                    : Positioned(
                        left: p.dx - 22,
                        top: p.dy - 22,
                        child: IgnorePointer(
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0x66FFFFFF),
                              border: Border.all(color: const Color(0xCCFFFFFF), width: 2),
                            ),
                          ),
                        ),
                      ),
              ),
            ]),
          ),
        ),
      ),
    ),
  ));
  run();
}

void mark(String type, String v) => events.add([frame, type, v]);

Future<void> send(String name, List<int> bytes) => html.HttpRequest.request('/kaydet?ad=$name&boy=440x957', method: 'POST', sendData: bytes);

Outcome? _lastOutcome;
Phase? _lastPhase;

Future<void> grab() async {
  game.stepEngine(stepTime: dt);
  if (game.phase != _lastPhase) {
    if (game.phase == Phase.flying) mark('s', 'kick');
    _lastPhase = game.phase;
  }
  final o = game.phase == Phase.result ? game.pitch.outcome : null;
  if (o != _lastOutcome) {
    if (o == Outcome.goal) {
      mark('s', 'net');
      mark('s', 'cheer');
    } else if (o == Outcome.saved || o == Outcome.wall) {
      mark('s', 'glove');
    } else if (o != null) {
      mark('s', 'ooh');
    }
    _lastOutcome = o;
  }
  SchedulerBinding.instance.scheduleFrame();
  await WidgetsBinding.instance.endOfFrame;
  final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final img = await b.toImage(pixelRatio: ratio);
  final d = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  await send('v${frame.toString().padLeft(5, '0')}', d!.buffer.asUint8List());
  frame++;
}

Future<void> hold(double s) async {
  for (var i = 0; i < (s / dt).round(); i++) {
    await grab();
  }
}

/// Üstünde [label] yazan düğmeye gerçek dokunuş gönderir.
Future<void> tap(String label) async {
  RenderBox? found;
  Element? at;
  void visit(Element e) {
    final x = e.widget;
    if (found == null && x is Text && x.data == label) {
      found = e.renderObject as RenderBox?;
      at = e;
    }
    if (found == null) e.visitChildren(visit);
  }
  (key.currentContext! as Element).visitChildren(visit);
  final r = found;
  if (r == null) return send('HATA_$label', [0]);
  // Listede aşağıdaysa kaydırılır.
  final scroll = Scrollable.maybeOf(at!);
  if (scroll != null) {
    final from = scroll.position.pixels;
    await scroll.position.ensureVisible(r, alignment: 0.4);
    final to = scroll.position.pixels;
    for (var i = 1; i <= 18 && to != from; i++) {
      scroll.position.jumpTo(from + (to - from) * Curves.easeInOut.transform(i / 18));
      await grab();
    }
  }
  await tapAt(r.localToGlobal(r.size.center(Offset.zero)));
}

Future<void> tapAt(Offset global) async {
  final root = key.currentContext!.findRenderObject()! as RenderBox;
  finger.value = root.globalToLocal(global);
  await hold(0.2);
  final id = 900 + frame;
  GestureBinding.instance.handlePointerEvent(PointerDownEvent(pointer: id, position: global));
  await grab();
  GestureBinding.instance.handlePointerEvent(PointerUpEvent(pointer: id, position: global));
  await hold(0.1);
  finger.value = null;
}

/// Gol olacak bir çizgi bulur: rastgele eğriler oyunun kendi fiziğiyle denenir.
List<Offset>? findStroke({bool wantGoal = true}) {
  final st = game.setup, cam = game.camera3d;
  final a = game.ballScreen;
  for (var t = 0; t < 700; t++) {
    final end = cam.project(Vec3(st.goalX + (rng.nextDouble() * 2 - 1) * (st.goalHW + 0.6), 0.4 + rng.nextDouble() * 2.4, st.distance));
    final d = end - a, len = d.distance;
    final bend = (rng.nextBool() ? 1 : -1) * (0.08 + rng.nextDouble() * 0.22);
    final c = a + d / 2 + Offset(-d.dy, d.dx) / len * len * bend;
    final pts = [
      for (var i = 0; i <= 40; i++)
        a * math.pow(1 - i / 40, 2).toDouble() + c * (2 * (1 - i / 40) * i / 40) + end * math.pow(i / 40, 2).toDouble()
    ];
    if (pts.any((p) => p.dx < 12 || p.dx > w - 12)) continue;
    var shot = ShotFitter(st, cam).fit(pts, power: game.adrenalineReady);
    if (shot == null) continue;
    if (st.pranks.contains(Prank.reverseSpin)) shot = Shot(shot.velocity, -shot.sideSpin);
    var ok = true;
    for (final pre in [0.0, 1.3, 2.1]) {
      final sim = FlightSim(st)..advance(pre);
      sim.kick(shot);
      for (var i = 0; i < 400 && sim.outcome == null; i++) {
        sim.advance(1 / 60);
      }
      if ((sim.outcome == Outcome.goal) != wantGoal) {
        ok = false;
        break;
      }
      if (!wantGoal && sim.outcome != Outcome.saved) ok = false;
    }
    if (ok) return pts;
  }
  return null;
}

Future<void> waitAiming() async {
  for (var i = 0; i < 240 && (game.phase != Phase.aiming || game.goalSliding); i++) {
    await grab();
  }
}

/// Parmakla çizer ve vurur. Gol olunca true.
Future<bool> shoot({bool wantGoal = true}) async {
  final pts = findStroke(wantGoal: wantGoal) ?? findStroke(wantGoal: false);
  if (pts == null) return false;
  finger.value = game.viewed(pts.first);
  await hold(0.15);
  for (final p in pts) {
    game.stroke.add(p);
    finger.value = game.viewed(p);
    if (game.stroke.length.isEven) await grab();
  }
  await hold(0.1);
  finger.value = null;
  game.shoot();
  for (var i = 0; i < 300 && game.phase != Phase.result; i++) {
    await grab();
  }
  await hold(2.0);
  return game.pitch.outcome == Outcome.goal;
}

/// Sıradaki bölüm: kartı gösterir, gol olana dek vurur.
Future<void> next(String caption, {double read = 2.2}) async {
  await waitAiming();
  mark('c', caption);
  await hold(read);
  for (var i = 0; i < 3; i++) {
    if (await shoot()) return;
    await waitAiming();
  }
}

/// Menüden PRACTICE açar ve [name] satırına dokunur.
Future<void> practice(String name, String caption, {double read = 3.0}) async {
  final root = key.currentContext!.findRenderObject()! as RenderBox;
  mark('c', 'Practice. Every boss and twist is open from the start.');
  await tapAt(root.localToGlobal(const Offset(w / 2, 36)));
  await hold(0.9);
  await tap('PRACTICE');
  await hold(0.9);
  await tap(name);
  await next(caption, read: read);
}

Future<void> run() async {
  while (!game.isLoaded || game.camera3d.width == 0) {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  await Future<void>.delayed(const Duration(seconds: 3));
  game.pauseEngine();
  timeDilation = 16;
  mark('c', 'Main menu. No account, no purchases, no ads.');
  await hold(2.6);
  await tap('PLAY');
  mark('c', 'Level 1. Draw a curve from the ball to the goal.');
  await hold(2.4);
  for (var i = 0; i < 3; i++) {
    if (await shoot()) break;
    await waitAiming();
  }
  await next('Level 2. More bend means more curve.', read: 0.8);
  await next('Level 3. The first twist, announced on a card.', read: 3.4);
  await practice('GIRAFFE', 'The giraffe boss.');
  await practice('INVISIBLE KEEPER', 'The keeper is invisible on purpose.');
  await practice('MIRROR SCREEN', 'The picture is mirrored on purpose.');
  await practice('TROLL', 'The troll boss.');
  await waitAiming();
  await hold(0.5);
  final root = key.currentContext!.findRenderObject()! as RenderBox;
  mark('c', 'The pause button opens the main menu.');
  await tapAt(root.localToGlobal(const Offset(w / 2, 32)));
  await hold(1.6);
  for (final (b, c) in const [
    ('CHAOS GUIDE', 'Chaos Guide describes every boss and twist.'),
    ('BALLS', 'Balls unlock by scoring goals. Looks only.'),
    ('PROFILE', 'Profile shows statistics and achievements.'),
    ('HOW TO PLAY', 'How to Play.'),
    ('CREDITS', 'Credits and licenses.'),
  ]) {
    mark('c', c);
    await tap(b);
    await hold(2.2);
    await tap('BACK');
    await hold(0.7);
  }
  mark('c', 'Daily Chaos. Six levels that change every day.');
  await tap('DAILY CHAOS');
  await hold(2.6);
  await shoot();
  mark('end', '');
  await send('log', utf8.encode(jsonEncode(events)));
  await send('_bitti', [0]);
}
