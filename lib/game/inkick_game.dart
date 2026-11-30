import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/text.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/painting.dart' show TextStyle, FontWeight, Shadow;

import '../physics/ball.dart';
import '../physics/body.dart';
import '../physics/camera.dart';
import '../physics/free_kick.dart';
import '../physics/kicker.dart';
import '../physics/shot_fitter.dart';
import '../physics/vec3.dart';
import '../render3d/renderer.dart';
import 'hype_banner.dart';
import 'kits.dart';
import 'projector.dart';
import 'scene3d.dart';
import 'scoring.dart';
import 'sketch.dart';
import 'stadium.dart';

enum Phase { aiming, runUp, flying, result }

/// Deneme sahnesi: çiz → vur → sonuç. Menüler ve bölümler sonraki adımlarda.
class InkickGame extends FlameGame {
  final _rng = math.Random();
  FreeKickSetup setup = FreeKickSetup.standard();
  Kit wallKit = Kit.samples.first;
  late Camera camera3d;

  Phase phase = Phase.aiming;
  /// Frikiğin dünyası: vuruştan önce de yaşar (kaleci yaylanır, baraj nefes alır).
  late FlightSim pitch = FlightSim(setup);

  /// Şutu atan oyuncu (kamera kurulunca oluşur).
  late Kicker kicker;
  Shot? _pendingShot;
  int _postSeen = 0;

  /// Top tasarımları: goller biriktikçe yenileri açılır; en yenisi takılır.
  int ballDesign = 0;
  String? toast;
  double toastAt = -10;

  /// Vuruş yapıldıysa dünya, yapılmadıysa null.
  FlightSim? get sim => pitch.kicked ? pitch : null;

  /// Çim ve zürafa postu dokuları (açılışta bir kez üretilir).
  Image? grass;
  Image? giraffeHide;
  final List<Offset> stroke = [];
  double _resultTimer = 0;

  /// Gol anındaki uçuş zamanı (file dalgalanması için).
  double? goalTime;

  int shots = 0;
  int goals = 0;

  /// Toplam puan, arka arkaya gol sayısı ve tribün coşkusu (0..1).
  int score = 0;
  int streak = 0;
  double hype = 0;
  Shot? _lastShot;

  /// Golün ya da heyecanlı anın tribüne verdiği geçici coşku (söner).
  double _burst = 0;

  /// Sahnedeki zaman (sn): figürlerin ve seyircinin hareketi için.
  double clock = 0;

  /// Seyircilerin o anki hareketliliği (0 sakin … 1 çılgın).
  double get crowdEnergy => math.min(1, 0.1 + 0.3 * hype + _burst);

  /// Adrenalin (0..1): iyi goller doldurur; dolunca sıradaki şut füze gibi gider.
  double adrenaline = 0;
  bool get adrenalineReady => adrenaline >= 1;

  /// Şu anki uçuş adrenalinli (hızlı) şut mu?
  bool powerShot = false;

  /// Kaçıncı frikik noktası; her 5.si boss (troll zürafa).
  int spot = 0;
  bool get bossKick => setup.hasGiraffe;
  double bossIntroAt = -10;

  /// Ekran sarsıntısının şiddeti (piksel); hızla söner.
  double shake = 0;

  late final Celebration celebration;
  late final HypeBanner banner;

  @override
  Color backgroundColor() => const Color(0xFF2E7BD6);

  @override
  Future<void> onLoad() async {
    grass = await makeGrassTexture();
    giraffeHide = await makeGiraffeTexture();
    add(StadiumBackdrop());
    add(PitchView());
    add(celebration = Celebration());
    add(Hud());
    add(banner = HypeBanner());
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    camera3d = Camera.forSetup(setup, size.x, size.y);
    if (phase == Phase.aiming) kicker = _makeKicker();
  }

  Kicker _makeKicker() => Kicker(
        ball: Vec3(setup.ballX, 0, 0),
        right: Vec3(camera3d.cosYaw, 0, -camera3d.sinYaw),
        forward: Vec3(camera3d.sinYaw, 0, camera3d.cosYaw),
      );

  Offset get ballScreen => camera3d.project(sim?.ball.pos ?? setup.ballStart);

  void shoot() {
    final power = adrenalineReady;
    final shot = ShotFitter(setup, camera3d).fit(stroke, power: power);
    if (shot == null) {
      stroke.clear();
      return;
    }
    // Önce şutçu koşar; top, ayağı değdiği anda yola çıkar.
    _pendingShot = shot;
    _lastShot = shot;
    powerShot = power;
    if (power) adrenaline = 0;
    goalTime = null;
    phase = Phase.runUp;
    kicker.startRun();
    shots++;
  }

  void _nextKick({required bool newSpot}) {
    if (newSpot) {
      spot++;
      final boss = spot % 5 == 4;
      setup = FreeKickSetup.standard(
        ballX: (_rng.nextDouble() * 12 - 6),
        distance: 18 + _rng.nextDouble() * 9,
        wallCount: boss ? 4 : 3 + _rng.nextInt(3),
        giraffe: boss,
      );
      if (boss) bossIntroAt = clock;
      wallKit = Kit.samples[_rng.nextInt(Kit.samples.length)];
      camera3d = Camera.forSetup(setup, size.x, size.y);
    }
    pitch = FlightSim(setup);
    kicker = _makeKicker();
    _pendingShot = null;
    _postSeen = 0;
    goalTime = null;
    stroke.clear();
    phase = Phase.aiming;
  }

  @override
  void update(double dt) {
    super.update(dt);
    clock += dt;
    shake = math.max(0, shake - dt * 30);
    _burst = math.max(0, _burst - dt * 0.22);
    final step = math.min(dt, 0.1);
    pitch.advance(step);
    if (kicker.advance(step, clock) && _pendingShot != null) {
      // Ayak topa değdi: top yola çıkar.
      pitch.kick(_pendingShot!);
      _pendingShot = null;
      phase = Phase.flying;
      shake = powerShot ? 9 : 2.5;
    }
    final s = pitch;
    if (!s.kicked) return;
    // Direğe çarpma: kıvılcım, sarsıntı, tribünde "Ooo!".
    while (_postSeen < s.postHits.length) {
      final hit = s.postHits[_postSeen++];
      celebration.sparks(camera3d.project(hit.at));
      shake = math.max(shake, 3 + hit.speed * 0.25);
      _burst = math.max(_burst, 0.4);
    }
    if (phase == Phase.flying) {
      // Top kaleye yaklaşırken tribün heyecanlanır.
      if (s.ball.pos.z > setup.distance * 0.6) _burst = math.max(_burst, 0.15);
      if (s.outcome != null) _onOutcome(s);
    } else if (phase == Phase.result) {
      _resultTimer += dt;
      final wait = s.outcome == Outcome.goal ? HypeBanner.duration : 2.2;
      if (_resultTimer > wait) {
        _nextKick(newSpot: s.outcome == Outcome.goal);
      }
    }
  }

  void _onOutcome(FlightSim s) {
    phase = Phase.result;
    _resultTimer = 0;
    kicker.react(happy: s.outcome == Outcome.goal);
    if (s.outcome == Outcome.goal) {
      goals++;
      _checkUnlock();
      streak++;
      goalTime = s.time;
      final report = Scoring.goalReport(sim: s, shot: _lastShot!, streak: streak);
      score += report.total;
      final before = hype;
      hype = math.min(1, hype + Scoring.hypeGain(report.total));
      // Güzel gol → daha çılgın tribün.
      _burst = 0.55 + 0.45 * math.min(1, report.total / 450);
      banner.show(report, hypeFrom: before, hypeTo: hype);
      adrenaline = math.min(1, adrenaline + Scoring.adrenalineGain(report.total));
      shake = (s.topCorner || setup.hasGiraffe || powerShot) ? 14 : 8;
      celebration.goal(big: s.topCorner || streak >= 3 || setup.hasGiraffe);
    } else {
      streak = 0;
      hype *= 0.6;
      if (s.outcome == Outcome.post) _burst = 0.45; // "Ooo!" — kıl payı
    }
  }

  /// Yeni top tasarımı açıldıysa takar ve haber verir.
  void _checkUnlock() {
    for (var i = BallDesign.all.length - 1; i > ballDesign; i--) {
      if (goals >= BallDesign.all[i].unlockGoals) {
        ballDesign = i;
        toast = 'YENİ TOP: ${BallDesign.all[i].name.toUpperCase()}';
        toastAt = clock;
        break;
      }
    }
  }

  double get resultTime => phase == Phase.result ? _resultTimer : 0;

  @override
  void render(Canvas canvas) {
    if (shake <= 0.05) return super.render(canvas);
    // Sarsıntı: hızlı, rastgele ama yumuşak titreşim.
    final dx = math.sin(clock * 83) * shake, dy = math.cos(clock * 71) * shake * 0.7;
    canvas.save();
    canvas.translate(dx, dy);
    super.render(canvas);
    canvas.restore();
  }
}

/// Kale, file, kaleci, baraj, top, iz ve çizilen eğri. Dokunmayı da bu alır.
class PitchView extends PositionComponent
    with DragCallbacks, HasGameReference<InkickGame> {
  bool _drawing = false;

  Camera get cam => game.camera3d;
  FreeKickSetup get setup => game.setup;

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    this.size = size;
  }

  // ---------- Dokunma ----------

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (game.phase != Phase.aiming) return;
    final p = event.localPosition.toOffset();
    final ball = game.ballScreen;
    final r = BallPhysics.radius * cam.pixelsPerMeter(setup.ballStart);
    // Çizgi topun üstünden ya da hemen yanından başlamalı.
    if ((p - ball).distance > r + 40) return;
    _drawing = true;
    game.stroke
      ..clear()
      ..add(p);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (!_drawing) return;
    final p = event.localEndPosition.toOffset();
    if ((p - game.stroke.last).distance > 4) game.stroke.add(p);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (!_drawing) return;
    _drawing = false;
    game.shoot();
  }

  // ---------- Çizim ----------

  @override
  void render(Canvas canvas) {
    final pr = Projector(cam);
    final w = game.pitch;
    final r3 = Renderer3D(cam);

    // 1) Güneşin yere düşürdüğü gölgeler (hepsi tek yolda: üst üste binince koyulaşmaz).
    // Hepsi aynı yönde dolanan çokgenler: tek yolda birleşir, tek bulanıklıkla çizilir.
    final shadow = Path();
    for (final b in [
      ...w.posts,
      ...w.keeper.body.bones,
      ...game.kicker.body.bones,
      for (final p in w.wall) ...p.bones,
    ]) {
      if (b.cosmetic) continue;
      r3.addShadow(shadow, b.a, b.b, b.r, b.rb);
    }
    r3.addShadow(shadow, w.ball.pos, w.ball.pos, BallPhysics.radius);
    canvas.drawPath(shadow, Paint()
      ..color = const Color(0x66281046)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6));

    // 2) File ve iz.
    _drawNet(canvas, pr);
    _drawTrail(canvas, pr);

    // 3) 3B modeller: direkler, kaleci, baraj, top. Hepsi birlikte derinliğe göre sıralanır.
    drawPosts(r3, [for (var i = 0; i < w.posts.length; i++) _wobbled(w, i)]);
    drawHuman(r3, w.keeper.body.bones, Look.keeperLook);
    drawHuman(r3, game.kicker.body.bones, Look.kickerLook);
    for (var i = 0; i < w.wall.length; i++) {
      if (i == setup.giraffeIndex) {
        drawGiraffe(r3, w.wall[i].bones, game.wallKit, hide: game.giraffeHide);
      } else {
        drawHuman(r3, w.wall[i].bones, Look.forWall(game.wallKit, i));
      }
    }
    final fire = game.adrenalineReady || (game.powerShot && game.phase == Phase.flying);
    drawBall(r3, w.ball.pos, w.spinAngle, w.rollAngle,
        fire: fire, design: BallDesign.all[game.ballDesign]);
    _flush3D(canvas, r3);
    if (fire) _drawFireGlow(canvas, pr, w.ball.pos);
    _drawVignette(canvas);

    _drawStroke(canvas);
  }

  /// Kenar yumuşatma: tarayıcıda (ve istenirse) 3B modeller [ssaa] kat büyük bir
  /// resme çizilip küçültülür; üçgen kenarlarındaki tırtıklar kaybolur.
  /// Telefonda çizim motoru kenarları zaten yumuşattığı için gerekmez.
  static bool supersample = kIsWeb;

  void _flush3D(Canvas canvas, Renderer3D r3) {
    if (!supersample) {
      r3.flush(canvas);
      return;
    }
    final dpr = PlatformDispatcher.instance.views.isEmpty
        ? 1.0
        : PlatformDispatcher.instance.views.first.devicePixelRatio;
    final k = math.min(3.0, 2 * dpr);
    final w = (game.size.x * k).ceil(), h = (game.size.y * k).ceil();
    final rec = PictureRecorder();
    final c = Canvas(rec)..scale(k);
    r3.flush(c);
    final pic = rec.endRecording();
    final img = pic.toImageSync(w, h);
    pic.dispose();
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        Rect.fromLTWH(0, 0, game.size.x, game.size.y), Paint()..filterQuality = FilterQuality.medium);
    img.dispose();
  }

  /// Ekran kenarlarında hafif mor kararma: gözü ortaya çeker.
  void _drawVignette(Canvas c) {
    final s = game.size;
    final rect = Rect.fromLTWH(0, 0, s.x, s.y);
    c.drawRect(
      rect,
      Paint()
        ..shader = Gradient.radial(
          Offset(s.x / 2, s.y * 0.48),
          s.y * 0.75,
          [const Color(0x00000000), const Color(0x00000000), const Color(0x8A1A0830)],
          const [0, 0.55, 1],
        ),
    );
  }

  /// Direk titremesi: çarpmadan sonra direğin ucu sönümlenerek sallanır (görsel).
  Bone _wobbled(FlightSim w, int i) {
    final p = w.posts[i];
    PostHit? hit;
    for (final h in w.postHits) {
      if (h.post == i) hit = h;
    }
    if (hit == null) return p;
    final t = w.time - hit.time;
    if (t > 1.2) return p;
    final amp = math.min(0.06, hit.speed * 0.004) * math.exp(-5 * t) * math.sin(t * 55);
    if (i == 2) {
      // Üst direk: ortası yukarı-aşağı titrer (uçlar direklere bağlı, az oynar).
      return Bone(p.a + Vec3(0, amp * 0.4, 0), p.b + Vec3(0, amp * 0.4, 0), p.r, p.part);
    }
    // Yan direk: tabanı sabit, tepesi sallanır.
    return Bone(p.a, p.b + Vec3(amp * (i == 0 ? 1 : -1), 0, amp * 0.5), p.r, p.part);
  }

  /// Adrenalin: topun etrafında alev gibi parıltı.
  void _drawFireGlow(Canvas c, Projector pr, Vec3 pos) {
    final r = BallPhysics.radius * pr.ppm(pos);
    final pulse = 0.75 + 0.25 * math.sin(game.clock * 12);
    final cpos = pr.project(pos);
    c.drawCircle(cpos, r * 2.4 * pulse, Paint()
      ..color = const Color(0x66FF5A1F)
      ..blendMode = BlendMode.plus
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.9 + 2));
  }

  /// File: gol olunca topun çarptığı yerde dışarı doğru dalgalanır.
  void _drawNet(Canvas c, Projector pr) {
    final d = setup.distance;
    const hw = FreeKickSetup.goalHalfWidth, gh = FreeKickSetup.goalHeight;
    const nd = FreeKickSetup.netDepth;
    const backTop = gh * 0.85;

    final sim = game.sim;
    final gt = game.goalTime;
    double bulge(double x, double y) {
      if (sim == null || gt == null) return 0;
      final t = sim.time - gt;
      final env = math.exp(-2.8 * t) * (0.75 + 0.25 * math.cos(16 * t));
      final b = sim.ball.pos;
      final dist2 = (x - b.x) * (x - b.x) + (y - b.y) * (y - b.y);
      return 0.55 * env * math.exp(-dist2 / 0.9);
    }

    Vec3 back(double x, double y) => Vec3(x, y, d + nd + bulge(x, y));

    // Arka yüzün hafif beyaz dolgusu (ağ dokusu hissi).
    pr.fillPolygon(c, [
      Vec3(-hw, 0, d + nd), Vec3(hw, 0, d + nd), Vec3(hw, backTop, d + nd), Vec3(-hw, backTop, d + nd),
    ], Paint()..color = const Color(0x14FFFFFF));

    final net = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 1;
    const cell = 0.25;
    for (var x = -hw; x <= hw + 1e-6; x += cell) {
      for (var y = 0.0; y < backTop - 1e-6; y += cell) {
        final y1 = math.min(y + cell, backTop);
        c.drawLine(pr.project(back(x, y)), pr.project(back(x, y1)), net);
      }
    }
    for (var y = 0.0; y <= backTop + 1e-6; y += cell) {
      for (var x = -hw; x < hw - 1e-6; x += cell) {
        c.drawLine(pr.project(back(x, y)), pr.project(back(x + cell, y)), net);
      }
    }
    // Yan fileler.
    for (final x in const [-hw, hw]) {
      for (var t = 0.0; t <= 1.0001; t += 0.125) {
        final z = d + nd * t;
        final top = gh + (backTop - gh) * t;
        c.drawLine(pr.project(Vec3(x, 0, z)), pr.project(Vec3(x, top, z)), net);
      }
      for (var y = 0.0; y <= gh; y += cell) {
        final yb = math.min(y, backTop);
        c.drawLine(pr.project(Vec3(x, y, d)), pr.project(Vec3(x, yb, d + nd)), net);
      }
    }
    // Üst file.
    for (var x = -hw; x <= hw + 1e-6; x += cell * 2) {
      c.drawLine(pr.project(Vec3(x, gh, d)), pr.project(back(x, backTop)), net);
    }
    // Arka destek borusu.
    final bar = Paint()
      ..color = const Color(0xFFB0B8C0)
      ..strokeWidth = math.max(1.5, 0.05 * pr.ppm(Vec3(0, 0, d + nd)))
      ..strokeCap = StrokeCap.round;
    c.drawLine(pr.project(Vec3(-hw, backTop, d + nd)), pr.project(Vec3(hw, backTop, d + nd)), bar);
    for (final x in const [-hw, hw]) {
      c.drawLine(pr.project(Vec3(x, 0, d + nd)), pr.project(Vec3(x, backTop, d + nd)), bar);
    }
  }

  /// Topun arkasında parlayan, gittikçe incelen iz.
  void _drawTrail(Canvas c, Projector pr) {
    final sim = game.sim;
    if (sim == null || sim.trail.length < 2) return;
    final n = sim.trail.length;
    final start = math.max(0, n - 90);
    final glow = Paint()
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final core = Paint()..strokeCap = StrokeCap.round;
    for (var i = start + 2; i < n; i += 2) {
      final t = (i - start) / (n - start); // 0 eski → 1 yeni
      final a = sim.trail[i - 2], b = sim.trail[i];
      final w = BallPhysics.radius * 2 * pr.ppm(b) * (0.25 + 0.6 * t);
      final pa = pr.project(a), pb = pr.project(b);
      c.drawLine(pa, pb, glow
        ..color = game.powerShot
            ? Color.fromRGBO(255, 80, 20, 0.6 * t)
            : Color.fromRGBO(255, 200, 60, 0.35 * t)
        ..strokeWidth = w * (game.powerShot ? 2.6 : 1.6));
      c.drawLine(pa, pb, core
        ..color = game.powerShot
            ? Color.fromRGBO(255, 230, 120, 0.9 * t)
            : Color.fromRGBO(255, 255, 230, 0.7 * t)
        ..strokeWidth = w * 0.45);
    }
  }

  /// Parmakla çizilen, ışıldayan eğri. Ucunda hedef halkası.
  void _drawStroke(Canvas c) {
    if (game.stroke.length < 2) return;
    final faded = game.phase != Phase.aiming;
    final path = Sketch.smoothPath(game.stroke);
    final alpha = faded ? 0.3 : 1.0;
    c.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 12
      ..color = Color.fromRGBO(80, 220, 255, 0.45 * alpha)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 4
      ..color = Color.fromRGBO(255, 255, 255, 0.95 * alpha));
    if (!faded) {
      final end = game.stroke.last;
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFF50DCFF);
      c.drawCircle(end, 11, ring);
      c.drawCircle(end, 3, Paint()..color = const Color(0xFFFFFFFF));
    }
  }
}

/// Gol kutlaması (konfeti + ışık patlaması) ve direk kıvılcımları.
class Celebration extends Component with HasGameReference<InkickGame> {
  final _rng = math.Random();
  final List<_Bit> _bits = [];
  double _flash = 0;

  static const _colors = [
    Color(0xFFFFD23F), Color(0xFFFF4D6D), Color(0xFF50DCFF),
    Color(0xFF7CFC6B), Color(0xFFFFFFFF), Color(0xFFB57CFF),
  ];

  void goal({bool big = false}) {
    _flash = big ? 0.55 : 0.35;
    final w = game.size.x;
    final count = big ? 180 : 110;
    for (var i = 0; i < count; i++) {
      final fromLeft = i.isEven;
      _bits.add(_Bit(
        pos: Offset(fromLeft ? -10 : w + 10, game.size.y * (0.15 + _rng.nextDouble() * 0.3)),
        vel: Offset((fromLeft ? 1 : -1) * (120 + _rng.nextDouble() * 260),
            -260 - _rng.nextDouble() * 320),
        color: _colors[_rng.nextInt(_colors.length)],
        size: 5 + _rng.nextDouble() * 6,
        spin: (_rng.nextDouble() - 0.5) * 14,
        life: 2.6,
        gravity: 420,
        drag: 0.9,
      ));
    }
  }

  void sparks(Offset at) {
    for (var i = 0; i < 26; i++) {
      final a = _rng.nextDouble() * 2 * math.pi;
      final s = 80 + _rng.nextDouble() * 220;
      _bits.add(_Bit(
        pos: at,
        vel: Offset(math.cos(a), math.sin(a)) * s,
        color: const Color(0xFFFFE08A),
        size: 2.5,
        spin: 0,
        life: 0.5,
        gravity: 300,
        drag: 0.5,
      ));
    }
  }

  @override
  void update(double dt) {
    _flash = math.max(0, _flash - dt * 1.4);
    for (final b in _bits) {
      b.vel = Offset(b.vel.dx * math.pow(b.drag, dt * 3), b.vel.dy + b.gravity * dt);
      b.pos += b.vel * dt;
      b.angle += b.spin * dt;
      b.age += dt;
    }
    _bits.removeWhere((b) => b.age > b.life);
  }

  @override
  void render(Canvas canvas) {
    if (_flash > 0) {
      canvas.drawRect(Rect.fromLTWH(0, 0, game.size.x, game.size.y),
          Paint()..color = Color.fromRGBO(255, 245, 200, _flash * 0.5));
    }
    final p = Paint();
    for (final b in _bits) {
      final fade = (1 - b.age / b.life).clamp(0.0, 1.0);
      p.color = b.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(b.pos.dx, b.pos.dy);
      canvas.rotate(b.angle);
      // Dönen konfeti: genişliği salınır, düz bir kâğıt parçası gibi.
      final wobble = math.cos(b.angle * 2).abs() * 0.8 + 0.2;
      canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: b.size * wobble, height: b.size * 0.6), p);
      canvas.restore();
    }
  }
}

class _Bit {
  Offset pos, vel;
  final Color color;
  final double size, spin, life, gravity, drag;
  double angle = 0, age = 0;
  _Bit({
    required this.pos,
    required this.vel,
    required this.color,
    required this.size,
    required this.spin,
    required this.life,
    required this.gravity,
    required this.drag,
  });
}

/// Skor tabelası, ipucu ve sonuç yazısı. (Geçici: metinler ileride dil dosyasına taşınacak.)
class Hud extends Component with HasGameReference<InkickGame> {
  static const _shadow = [Shadow(blurRadius: 8, color: Color(0xAA000000), offset: Offset(0, 3))];

  final _score = TextPaint(
    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFFFFFFFF)),
  );
  final _small = TextPaint(
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFB9C2D8)),
  );
  final _tiny = TextPaint(
    style: const TextStyle(
        fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFE8ECF5), letterSpacing: 1.2),
  );
  final _hint = TextPaint(
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFFFFFFFF)),
  );

  TextPaint _big(Color color) => TextPaint(
        style: TextStyle(
          fontSize: 54,
          fontWeight: FontWeight.w900,
          color: color,
          letterSpacing: 2,
          shadows: _shadow,
        ),
      );

  void _pill(Canvas c, Rect r) {
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
        Paint()..color = const Color(0xAA0B1A33));
    c.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0x55FFFFFF));
  }

  @override
  void render(Canvas canvas) {
    final s = game.size;

    // Sağ üst: puan ve gol / atış.
    final scoreText = '${game.score}';
    final sub = '${game.goals}/${game.shots}';
    final sw = _score.getLineMetrics(scoreText).width + _small.getLineMetrics(sub).width + 14;
    final scoreRect = Rect.fromLTWH(s.x - sw - 40, 14, sw + 28, 36);
    _pill(canvas, scoreRect);
    _score.render(canvas, scoreText, Vector2(scoreRect.left + 14, scoreRect.center.dy),
        anchor: Anchor.centerLeft);
    _small.render(canvas, sub, Vector2(scoreRect.right - 14, scoreRect.center.dy),
        anchor: Anchor.centerRight);

    // Sol üst: tribün coşkusu çubuğu ve seri.
    final barRect = Rect.fromLTWH(14, 14, math.min(150, s.x * 0.38), 36);
    _pill(canvas, barRect);
    final trackL = barRect.left + 14, trackR = barRect.right - 14;
    _tiny.render(canvas, game.streak >= 2 ? 'COŞKU  ·  SERİ ${game.streak}' : 'COŞKU',
        Vector2(trackL, barRect.top + 11), anchor: Anchor.centerLeft);
    final track = RRect.fromLTRBR(trackL, barRect.top + 20, trackR, barRect.top + 27, const Radius.circular(4));
    canvas.drawRRect(track, Paint()..color = const Color(0x44FFFFFF));
    if (game.hype > 0.01) {
      canvas.drawRRect(
        RRect.fromLTRBR(trackL, barRect.top + 20, trackL + (trackR - trackL) * game.hype,
            barRect.top + 27, const Radius.circular(4)),
        Paint()
          ..shader = Gradient.linear(Offset(trackL, 0), Offset(trackR, 0),
              [const Color(0xFFFFE14D), const Color(0xFFFF8A3D), const Color(0xFFFF3D6E)], const [0, 0.5, 1]),
      );
    }

    // Sol üst, ikinci satır: adrenalin çubuğu.
    final adr = Rect.fromLTWH(14, 56, barRect.width, 26);
    _pill(canvas, adr);
    final aL = adr.left + 12, aR = adr.right - 12;
    final ready = game.adrenalineReady;
    final pulse = ready ? 0.6 + 0.4 * math.sin(game.clock * 10) : 1.0;
    canvas.drawRRect(RRect.fromLTRBR(aL, adr.center.dy - 4, aR, adr.center.dy + 4, const Radius.circular(4)),
        Paint()..color = const Color(0x44FFFFFF));
    if (game.adrenaline > 0.01) {
      canvas.drawRRect(
        RRect.fromLTRBR(aL, adr.center.dy - 4, aL + (aR - aL) * game.adrenaline, adr.center.dy + 4,
            const Radius.circular(4)),
        Paint()
          ..shader = Gradient.linear(Offset(aL, 0), Offset(aR, 0),
              [const Color(0xFFFF3D3D), Color.fromRGBO(255, 230, 80, pulse)]),
      );
    }
    _tiny.render(canvas, 'ADRENALİN', Vector2(aL + 2, adr.center.dy), anchor: Anchor.centerLeft);

    if (game.phase == Phase.aiming && game.stroke.isEmpty) {
      final hint = ready ? 'ADRENALİN DOLU! Füze şut için çiz' : 'Toptan kaleye bir eğri çiz';
      final hw = _hint.getLineMetrics(hint).width;
      final r = Rect.fromCenter(center: Offset(s.x / 2, s.y * 0.93), width: hw + 32, height: 38);
      _pill(canvas, r);
      if (ready) {
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Color.fromRGBO(255, 120, 40, pulse));
      }
      _hint.render(canvas, hint, Vector2(r.center.dx, r.center.dy), anchor: Anchor.center);
    }

    // Yeni top açıldı bildirimi.
    final ts = game.clock - game.toastAt;
    if (game.toast != null && ts < 2.6) {
      final a = ts < 0.25 ? ts / 0.25 : (ts > 2.2 ? (2.6 - ts) / 0.4 : 1.0);
      final tp = TextPaint(
        style: TextStyle(
            fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.5,
            color: Color.fromRGBO(255, 210, 63, a)),
      );
      final tw = tp.getLineMetrics(game.toast!).width;
      final r = Rect.fromCenter(center: Offset(s.x / 2, 108), width: tw + 36, height: 34);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(17)),
          Paint()..color = Color.fromRGBO(40, 10, 70, 0.85 * a));
      tp.render(canvas, game.toast!, Vector2(r.center.dx, r.center.dy), anchor: Anchor.center);
    }

    // Boss girişi: "BOSS · TROLL ZÜRAFA BARAJDA!"
    final since = game.clock - game.bossIntroAt;
    if (game.bossKick && game.phase == Phase.aiming && since < 2.4) {
      final a = since < 0.2 ? since / 0.2 : (since > 2.0 ? (2.4 - since) / 0.4 : 1.0);
      final y = s.y * 0.5;
      canvas.drawRect(Rect.fromLTWH(0, y - 44, s.x, 88),
          Paint()..color = Color.fromRGBO(120, 0, 40, 0.75 * a));
      final boss = TextPaint(
        style: TextStyle(
            fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 6,
            color: Color.fromRGBO(255, 210, 63, a)),
      );
      final name = TextPaint(
        style: TextStyle(
            fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 1,
            color: Color.fromRGBO(255, 255, 255, a), shadows: _shadow),
      );
      boss.render(canvas, 'BOSS', Vector2(s.x / 2, y - 18), anchor: Anchor.center);
      const title = 'TROLL ZÜRAFA BARAJDA!';
      final tw = name.getLineMetrics(title).width;
      canvas.save();
      canvas.translate(s.x / 2, y + 14);
      final fit = math.min(1.0, (s.x - 32) / tw);
      canvas.scale(fit);
      name.render(canvas, title, Vector2.zero(), anchor: Anchor.center);
      canvas.restore();
    }

    final sim = game.sim;
    if (game.phase == Phase.result && sim != null) {
      final (text, color) = switch (sim.outcome!) {
        Outcome.goal => sim.topCorner
            ? ('DOKSAN!', const Color(0xFFFF4DD2))
            : (sim.offThePost ? ('DİREKTEN GOL!', const Color(0xFFFFD23F)) : ('GOL!', const Color(0xFFFFD23F))),
        Outcome.saved => sim.caught
            ? ('TUTTU!', const Color(0xFFFFFFFF))
            : ('ÇELDİ!', const Color(0xFFFFFFFF)),
        Outcome.wall => ('BARAJ', const Color(0xFFFFFFFF)),
        Outcome.post => (sim.postHits.isNotEmpty && sim.postHits.last.crossbar ? 'ÜST DİREK!' : 'DİREK!',
            const Color(0xFFFFE08A)),
        Outcome.miss => ('DIŞARI', const Color(0xFFFFFFFF)),
      };
      // Yazı büyüyerek gelir.
      final t = game.resultTime;
      final scale = t < 0.25 ? 0.4 + 0.8 * (t / 0.25) : 1.2 - 0.2 * math.min(1, (t - 0.25) / 0.2);
      canvas.save();
      canvas.translate(s.x / 2, s.y * (sim.outcome == Outcome.goal ? 0.4 : 0.45));
      final big = _big(color);
      // Dar ekranda uzun yazı ("DİREKTEN GOL!") taşmasın.
      final width = big.getLineMetrics(text).width;
      final fit = math.min(1.0, (s.x - 40) / (width * 1.2));
      canvas.scale(scale * fit);
      big.render(canvas, text, Vector2.zero(), anchor: Anchor.center);
      canvas.restore();
    }
  }
}
