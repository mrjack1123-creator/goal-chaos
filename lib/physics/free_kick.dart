import 'dart:math' as math;

import 'ball.dart';
import 'body.dart';
import 'keeper.dart';
import 'vec3.dart';

export 'keeper.dart' show KeeperSkill;

/// Bir frikik pozisyonu: topun yeri, baraj, kaleci, rüzgâr.
/// Kale ağzının ortası x = 0, kale çizgisi z = [distance].
class FreeKickSetup {
  static const double goalHalfWidth = 3.66;
  static const double goalHeight = 2.44;
  static const double postRadius = 0.06;
  static const double netDepth = 1.6;
  static const double wallDistance = 9.15;
  static const double wallPlayerWidth = 0.55;
  static const double wallHeight = 1.85;

  /// Zürafanın boynu ve başı bu yüksekliğe kadar uzanır (m).
  static const double giraffeHeight = 3.35;

  /// Topun yana kayması (m); eksi = sol.
  final double ballX;

  /// Kale ağzının ortası (m). Normalde 0; kayan kale şakasında kayar.
  final double goalX;

  /// Topun kale çizgisine uzaklığı (m).
  final double distance;
  final int wallCount;
  final double wallX;
  final Vec3 wind;
  final KeeperSkill keeper;

  /// Baraj vuruş anında zıplar mı?
  final bool wallJumps;

  /// Bu frikiğin trol şakaları.
  final Set<Prank> pranks;

  /// Boss: barajda zürafa varsa onun sırası (-1 = yok).
  final int giraffeIndex;

  /// Boss: kaleci ayı mı? (İri ve uzun kollu ama geç tepki verir, yavaş uçar.)
  final bool bearKeeper;

  /// Boss: baraj kertenkele adamlardan mı? (Çok yüksek zıplarlar; zıplayınca altları açılır.)
  final bool lizardWall;

  /// Kertenkele adamın bacak boyu ölçeği ([buildHuman] boyu; üst gövde [BodyShape.lizard] ile
  /// uzar, toplam ~2,35 m) ve zıplama hızı (m/sn; ~1,6 m yükselir).
  static const lizardHeight = 1.93, lizardJump = 5.6;

  /// Boss: kaleci trol mü? (Dev, üst direğe yetişir; çok yavaş ve yere eğilemez.)
  final bool trollKeeper;

  /// Trolün yeteneği: geç tepki, çok yavaş, yana yatamaz, eli 1 m'nin altına inmez.
  static const trollSkill = KeeperSkill(
      reaction: 0.3, diveSpeed: 3.8, maxDive: 1.3, handSpeed: 7, read: 0.35, catchSpeed: 22, maxRoll: 0.5, minHandY: 1.0);

  /// Boss: kaleci timsah mı? (Yerde yatar: alçak topları keser, doksanlar açık.)
  final bool crocKeeper;

  /// Timsahın yeteneği: hızlı kayar, geniş alan; tutabileceği top yavaş olmalı.
  static const crocSkill = KeeperSkill(reaction: 0.28, diveSpeed: 4.6, maxDive: 2.3, read: 0.3, catchSpeed: 14);

  /// Ayının yeteneği: geç tepki, yavaş dalış, falsoyu az okur (tasarım 4.6).
  static const bearSkill = KeeperSkill(reaction: 0.34, diveSpeed: 6.0, maxDive: 2.1, handSpeed: 9, read: 0.3, catchSpeed: 24);

  const FreeKickSetup({
    required this.ballX,
    required this.distance,
    required this.wallCount,
    required this.wallX,
    this.goalX = 0,
    this.wind = Vec3.zero,
    this.keeper = const KeeperSkill(),
    this.wallJumps = true,
    this.giraffeIndex = -1,
    this.pranks = const {},
    this.bearKeeper = false,
    this.crocKeeper = false,
    this.lizardWall = false,
    this.trollKeeper = false,
  });

  /// Aynı pozisyon, kale başka yerde (baraj ve top yerinde kalır).
  FreeKickSetup withGoalX(double x) => FreeKickSetup(
        ballX: ballX,
        distance: distance,
        wallCount: wallCount,
        wallX: wallX,
        goalX: x,
        wind: wind,
        keeper: keeper,
        wallJumps: wallJumps,
        giraffeIndex: giraffeIndex,
        pranks: pranks,
        bearKeeper: bearKeeper,
        crocKeeper: crocKeeper,
        lizardWall: lizardWall,
        trollKeeper: trollKeeper,
      );

  bool get hasGiraffe => giraffeIndex >= 0 && giraffeIndex < wallCount;

  /// Zürafa yan durur, boynu kaleye yakın (iç) taraftadır: +1 sağa, -1 sola.
  double get giraffeFacing => ballX <= 0 ? 1 : -1;

  /// Zürafa boynunun x konumu (yaklaşık).
  double get giraffeNeckX => wallPlayerX(giraffeIndex) + 0.5 * giraffeFacing;

  /// Barajı, topa yakın direği kapatacak biçimde yerleştirir (gerçek maçlardaki gibi).
  factory FreeKickSetup.standard({
    double ballX = -2.0,
    double distance = 22,
    int wallCount = 4,
    Vec3 wind = Vec3.zero,
    KeeperSkill keeper = const KeeperSkill(),
    bool wallJumps = true,
    bool giraffe = false,
    bool bear = false,
    bool croc = false,
    bool lizards = false,
    bool troll = false,
    Set<Prank> pranks = const {},
  }) {
    final side = ballX <= 0 ? -1.0 : 1.0;
    final nearPost = side * halfWidthFor(pranks);
    final lineAtWall = ballX + (nearPost - ballX) * wallDistance / distance;
    final spacing = spacingFor(lizards, pranks);
    final wallX = lineAtWall - side * (wallCount * spacing / 2 - 0.25);
    return FreeKickSetup(
      ballX: ballX,
      distance: distance,
      wallCount: wallCount,
      wallX: wallX,
      wind: wind,
      keeper: troll ? trollSkill : (bear ? bearSkill : (croc ? crocSkill : keeper)),
      bearKeeper: bear,
      crocKeeper: croc,
      lizardWall: lizards,
      trollKeeper: troll,
      pranks: pranks,
      // Kertenkeleler her zaman zıplar (zayıf yanları da bu: altları açılır).
      wallJumps: lizards || wallJumps,
      // Zürafa barajın kaleye en yakın (iç) ucunda durur: üstten aşırtmayı keser.
      giraffeIndex: giraffe ? (side < 0 ? wallCount - 1 : 0) : -1,
    );
  }

  Vec3 get ballStart => Vec3(ballX, ballRadius, 0);

  /// Daralan kale şakasında dar, yoksa normal yarım genişlik.
  static const double narrowHalfWidth = 2.8;
  static double halfWidthFor(Set<Prank> p) => p.contains(Prank.narrowGoal) ? narrowHalfWidth : goalHalfWidth;
  double get goalHW => halfWidthFor(pranks);

  /// Dev / mini top şakasında topun büyüklüğü (çarpışma ve çizim).
  double get ballScale => pranks.contains(Prank.giantBall) ? 1.5 : (pranks.contains(Prank.miniBall) ? 0.8 : 1.0);
  double get ballRadius => BallPhysics.radius * ballScale;

  /// Barajdaki oyuncuların aralığı: kertenkele adamlar geniştir (iç içe girmesinler).
  static const double lizardSpacing = 0.95;

  /// Dev baraj şakasında oyuncuların boy ölçeği ve aralığı.
  static const double giantWallScale = 1.35, giantSpacing = 0.7;

  /// Barajdaki sıradan oyuncuların boy ölçeği (dev baraj şakasında büyür).
  double get wallScale => pranks.contains(Prank.giantWall) && !lizardWall ? giantWallScale : 1.0;
  static double spacingFor(bool lizards, Set<Prank> p) =>
      lizards ? lizardSpacing : (p.contains(Prank.giantWall) ? giantSpacing : wallPlayerWidth);
  double get wallSpacing => spacingFor(lizardWall, pranks);

  /// Bir oyunun kaç gol istediği (iki top şakasında 2).
  int get goalsNeeded => pranks.contains(Prank.twoBalls) ? 2 : 1;

  double get wallHalfWidth => wallCount * wallSpacing / 2;

  /// Barajdaki i. oyuncunun boyu (her biri biraz farklı: 1,79–1,91 m).
  static double wallPlayerHeight(int i) => 1.79 + ((i * 37) % 5) * 0.03;

  /// Barajdaki i. oyuncunun ortası (x).
  double wallPlayerX(int i) =>
      wallX + (i - (wallCount - 1) / 2) * wallSpacing;
}

enum Outcome { goal, saved, wall, post, miss }

/// Trol Kulesi şakaları (tasarım 4.0). Her kat 1–2 tanesini getirir.
enum Prank {
  /// Çizilen eğrinin falsosu ters döner (oyun tarafında, vuruş hesaplanırken).
  reverseSpin('REVERSED CURVE', 'Curve spin is reversed!'),

  /// Rüzgâr uçuş sırasında yön değiştirir.
  storm('STORM', 'The wind changes direction mid-air!'),

  /// Yere değen top kayar, zıplamaz.
  ice('ICY PITCH', 'The ball slides and will not bounce!'),

  /// Vuruş anında baraj topun öbür yanına ışınlanır.
  teleportWall('TELEPORTING WALL', 'The wall jumps to the other side when you kick!'),

  /// Kalede iki kaleci var.
  twinKeeper('TWIN KEEPERS', 'Two keepers in goal!'),

  /// Kale her vuruştan önce başka yere kayar.
  slidingGoal('SLIDING GOAL', 'The goal moves before every shot!'),

  /// Kale çok dar.
  narrowGoal('NARROW GOAL', 'The goal shrank!'),

  /// Kaleci görünmez (gol ya da kurtarışa dek).
  invisibleKeeper('INVISIBLE KEEPER', 'The keeper is invisible!'),

  /// Direkler lastik: top daha sert geri fırlar.
  rubberPosts('RUBBER POSTS', 'The posts bounce the ball back hard!'),

  /// Kalenin önünde balonlar süzülür; topa değince patlar ve topu yavaşlatır.
  balloons('BALLOONS', 'Balloons drift in from the stands!'),

  /// Top çok büyük.
  giantBall('GIANT BALL', 'The ball is huge!'),

  /// Top çok küçük.
  miniBall('MINI BALL', 'The ball is tiny!'),

  /// Atış için süre var (oyun tarafında).
  timedShot('SHOT CLOCK', 'Shoot before time runs out!'),

  /// Ekran sağdan sola ayna gibi döner (görüntü ve dokunuş oyun tarafında).
  mirrorScreen('MIRROR SCREEN', 'The screen is flipped like a mirror!'),

  /// Top ıslak: falso tutmaz, top biraz yavaş uçar (vuruş hesaplanırken, oyun tarafında).
  wetBall('WET BALL', 'The ball is wet: no curve!'),

  /// Kamera yan yatar (görüntü ve dokunuş oyun tarafında).
  tiltCam('TILTED CAMERA', 'The camera is tilted!'),

  /// Barajdakiler dev gibi uzun: üstünden aşmak neredeyse imkânsız.
  giantWall('GIANT WALL', 'The wall grew huge: no way over!'),

  /// Bölümü geçmek için iki gol gerekir (oyun tarafında).
  twoBalls('TWO BALLS', 'You need two goals this level!');

  const Prank(this.title, this.hint);
  final String title, hint;
}

/// Balonlar şakasındaki bir balon: yerinde hafifçe süzülür, topa değince patlar.
class Balloon {
  Balloon(this.home, this.radius, this.phase, this.colorIndex);
  final Vec3 home;
  final double radius, phase;
  final int colorIndex;
  bool popped = false;

  Vec3 at(double t) => home + Vec3(math.sin(t * 0.9 + phase) * 0.45, math.sin(t * 1.4 + phase * 2) * 0.2, 0);
}

/// Barajdaki oyuncunun hâli (çizim de bunu kullanır).
enum WallPose { idle, flinch, despair, cheer }

/// Topun ilk değdiği şey.
enum Touch { none, wall, keeper, post }

/// Frikiğin tüm dünyası: top, baraj, kaleci, direkler, file, zemin.
///
/// Her şey aynı küçük adımlarla (1/480 sn) ilerler. Top; kalecinin ve
/// barajın kemik kapsüllerine, direklere ve fileye gerçekten çarpar.
/// Sonuç bu çarpışmalardan çıkar, "şuraya geldiyse kurtardı say" kuralı yoktur.
class FlightSim {
  static const double dt = 1 / 480;
  static const double maxTime = 5.0;

  final FreeKickSetup setup;
  BallState ball;
  double time = 0;

  /// Vuruş yapıldı mı? (Yapılmadıysa dünya bekler: kaleci yaylanır, baraj nefes alır.)
  bool kicked = false;
  double _kickTime = 0;

  Outcome? outcome;
  Touch firstTouch = Touch.none;
  bool _touchedPost = false;
  double? _deadAt;

  /// Gol direğe çarpıp girdiyse.
  bool offThePost = false;

  /// Gol bir "doksan"a (üst köşe) girdiyse.
  bool topCorner = false;

  /// Topun geçtiği yerler (iz çizmek için, ~120 Hz).
  final List<Vec3> trail = [];
  double _trailTimer = 0;

  /// Topun görsel dönüş açıları (desen için).
  double spinAngle = 0, rollAngle = 0;

  late final Keeper keeper;

  /// İkiz kaleci şakasında ikinci kaleci (yoksa null).
  Keeper? twin;

  /// Balonlar şakasındaki balonlar ve patlayanların yerleri (ses/konfeti için).
  final List<Balloon> balloons = [];
  final List<Vec3> balloonPops = [];

  /// Topu tutan kaleci (tutulduysa).
  Keeper? _holder;

  Iterable<Keeper> get keepers => [keeper, if (twin != null) twin!];
  final List<Body> wall = [];
  final List<Bone> posts;
  WallPose wallPose = WallPose.idle;

  /// Kaleci topu tuttu mu (çelmek yerine)?
  bool caught = false;

  /// Direğe çarpmalar: hangi direk (0 sol, 1 sağ, 2 üst), ne zaman, ne hızla.
  final List<PostHit> postHits = [];

  /// Son çarpışmanın gücü (ses ve kıvılcım için).
  double lastImpact = 0;
  Vec3 lastImpactAt = Vec3.zero;
  Touch lastImpactKind = Touch.none;

  FlightSim(this.setup, [Shot? shot])
      : ball = BallState(pos: setup.ballStart, vel: Vec3.zero),
        posts = _posts(setup.distance, setup.goalX, setup.goalHW) {
    if (setup.pranks.contains(Prank.balloons)) {
      final rnd = math.Random((setup.distance * 100).round() ^ (setup.ballX * 1000).round());
      const n = 4;
      for (var i = 0; i < n; i++) {
        final z = FreeKickSetup.wallDistance + 2.5 + (setup.distance - FreeKickSetup.wallDistance - 5) * (i + 0.5) / n;
        final lineX = setup.ballX + (setup.goalX - setup.ballX) * z / setup.distance;
        balloons.add(Balloon(
            Vec3(lineX + (rnd.nextDouble() * 2 - 1) * 1.8, 1.0 + rnd.nextDouble() * 2.0, z),
            0.38 + rnd.nextDouble() * 0.12,
            rnd.nextDouble() * 6.28,
            i * 2 + rnd.nextInt(2)));
      }
    }
    final gx = setup.goalX;
    final keeperX = gx +
        Keeper.bisectorX(setup.ballX - gx, setup.distance, setup.goalHW, setup.distance - 0.45,
            wall: setup.wallCount > 0);
    final twinOn = setup.pranks.contains(Prank.twinKeeper) && !setup.crocKeeper;
    final x1 = twinOn ? (keeperX - 1.25).clamp(gx - 2.6, gx + 2.6) : keeperX;
    keeper = setup.crocKeeper
        // Timsahın başı uzak direğe doğru (falsolu şutlar çoğunlukla oraya gider).
        ? CrocKeeper(skill: setup.keeper, homeX: keeperX, z: setup.distance - 0.45, dir: setup.ballX <= 0 ? 1 : -1)
        : Keeper(
            skill: twinOn ? setup.keeper.slower() : setup.keeper,
            homeX: x1,
            z: setup.distance - 0.45,
            shape: setup.trollKeeper ? BodyShape.troll : (setup.bearKeeper ? BodyShape.bear : BodyShape.human),
            height: setup.trollKeeper ? 2.69 : 1.88,
          );
    if (twinOn) {
      twin = Keeper(
        skill: setup.keeper.slower(),
        homeX: (keeperX + 1.25).clamp(gx - 2.6, gx + 2.6),
        z: setup.distance - 0.45,
      );
    }
    for (var i = 0; i < setup.wallCount; i++) {
      wall.add(Body());
    }
    _poseWall(0);
    trail.add(ball.pos);
    if (shot != null) kick(shot);
  }

  static List<Bone> _posts(double d, double gx, double hw) {
    const gh = FreeKickSetup.goalHeight;
    const r = FreeKickSetup.postRadius;
    return [
      Bone(Vec3(gx - hw, 0, d), Vec3(gx - hw, gh, d), r, Part.torso),
      Bone(Vec3(gx + hw, 0, d), Vec3(gx + hw, gh, d), r, Part.torso),
      Bone(Vec3(gx - hw, gh, d), Vec3(gx + hw, gh, d), r, Part.torso),
    ];
  }

  void kick(Shot shot) {
    kicked = true;
    _kickTime = time;
    ball = BallState(pos: setup.ballStart, vel: shot.velocity, spin: Vec3(0, shot.sideSpin, 0));
    trail
      ..clear()
      ..add(ball.pos);
  }

  /// Vuruştan bu yana geçen süre.
  double get flightTime => kicked ? time - _kickTime : 0;

  bool get finished =>
      kicked && (flightTime >= maxTime || (_deadAt != null && time - _deadAt! > 1.2));

  /// [seconds] kadar ilerletir (içeride sabit adımlarla).
  void advance(double seconds) {
    var remaining = seconds;
    while (remaining > 1e-9) {
      final h = math.min(dt, remaining);
      _lastSub = remaining - h <= 1e-9;
      _step(h);
      remaining -= h;
    }
  }

  // Hız: baraj ve kaleci iskeleti yalnızca top yakınındayken (çarpışma için) ya da
  // karenin son alt adımında (çizim için) yeniden kurulur. Aradaki süre birikir,
  // böylece kemik hızları (çarpışmada itme) doğru kalır.
  bool _lastSub = true;
  double _wallDt = 0;

  bool get _ballNearWall =>
      kicked && (ball.pos.z - FreeKickSetup.wallDistance).abs() < 2.0;
  bool get _ballNearKeeper => kicked && ball.pos.z > keeper.z - 3.0;

  void _step(double h) {
    time += h;
    _wallDt += h;
    final poseWall = _lastSub || _ballNearWall;
    final poseKeeper = _lastSub || _ballNearKeeper;
    if (!kicked) {
      for (final k in keepers) {
        k.idle(time, h, pose: _lastSub);
      }
      if (poseWall) {
        _poseWall(_wallDt);
        _wallDt = 0;
      }
      return;
    }
    final live = outcome == null;
    if (live) {
      for (final k in keepers) {
        k.step(flightTime, h, ball, ballLive: ball.vel.z > 0, wind: windAt(flightTime), pose: poseKeeper);
      }
    } else {
      for (final k in keepers) {
        k.settle(flightTime, h, pose: poseKeeper);
      }
    }
    if (poseWall) {
      _poseWall(_wallDt);
      _wallDt = 0;
    }

    // Tutulan top kalecinin ellerinde kalır.
    if (caught) {
      ball = BallState(pos: (_holder ?? keeper).holdPoint, vel: Vec3.zero);
      _trailTimer += h;
      return;
    }

    var next = BallPhysics.step(ball, h, wind: windAt(flightTime));
    next = _collideBodies(next);
    next = _collideNet(next);
    next = _ground(next, h);
    ball = next;

    _checkGoal();
    _checkDead();
    _visualSpin(h);

    _trailTimer += h;
    if (_trailTimer >= 1 / 120) {
      _trailTimer = 0;
      trail.add(ball.pos);
    }
  }

  // ---------- Baraj ----------

  void _poseWall(double h) {
    final t = flightTime;
    // Işınlanan baraj: vuruştan 0,06 sn sonra baraj, top–kale ortası çizgisinin öbür yanına geçer.
    if (kicked && t > 0.06 && wallShift == 0 && setup.pranks.contains(Prank.teleportWall) && setup.wallCount > 0) {
      final mid = setup.ballX * (1 - FreeKickSetup.wallDistance / setup.distance);
      wallShift = 2 * (mid - setup.wallX);
    }
    final pose = _currentWallPose();
    wallPose = pose;
    for (var i = 0; i < setup.wallCount; i++) {
      final x = setup.wallPlayerX(i) + wallShift;
      final phase = i * 1.7;
      // Her oyuncunun kendi karakteri: zıplama anı ve gücü, el duruşu, tepki biçimi ve gecikmesi.
      const delays = [0.0, 0.045, 0.015, 0.06, 0.03];
      const lifts = [0.0, 0.04, -0.02, 0.06, 0.02];
      const elbows = [0.0, 0.04, 0.02, -0.02, 0.05];
      const sadStyles = [ArmStyle.head, ArmStyle.hips, ArmStyle.knees, ArmStyle.head, ArmStyle.hips];
      const happyStyles = [ArmStyle.up, ArmStyle.fist, ArmStyle.up, ArmStyle.fist, ArmStyle.up];
      final jumpV = setup.lizardWall ? FreeKickSetup.lizardJump + 0.15 * (i % 2) : 2.1 + 0.25 * ((i * 37) % 3);
      // Tepki sırayla gelir: önce biri, sonra öbürleri (robot gibi aynı anda değil).
      final reacted = _outcomeAt == null || time - _outcomeAt! > 0.08 + 0.13 * ((i * 3) % 5);
      final p = (pose == WallPose.despair || pose == WallPose.cheer) && !reacted ? WallPose.idle : pose;
      var lift = 0.0;
      if (kicked && setup.wallJumps && i != setup.giraffeIndex) {
        // Kertenkeleler vuruşla neredeyse aynı anda sıçrar (çevik): top geldiğinde havadadır.
        final tj = t - (setup.lizardWall ? 0.3 * delays[i % 5] : 0.12 + delays[i % 5]);
        if (tj > 0) lift = math.max(0, jumpV * tj - 0.5 * BallPhysics.g * tj * tj);
      }
      if (p == WallPose.cheer) lift = (0.12 + 0.05 * (i % 2)) * math.sin(time * (7.5 + i * 0.6) + phase).abs();
      final List<Bone> bones;
      if (i == setup.giraffeIndex) {
        bones = buildGiraffe(
          Vec3(x, 0, FreeKickSetup.wallDistance),
          sway: switch (pose) {
            WallPose.idle => 0.08 * math.sin(time * 1.6),
            WallPose.flinch => 0.1,
            WallPose.cheer => 0.1 * math.sin(time * 9),
            WallPose.despair => 0.22 * math.sin(time * 11), // "olamaz" diye başını sallar
          },
          droop: pose == WallPose.despair ? 0.55 : 0,
          hop: pose == WallPose.cheer ? 0.1 * math.sin(time * 8).abs() : 0,
          dir: setup.giraffeFacing,
        );
      } else {
        final breath = p == WallPose.idle ? 0.01 * math.sin(time * (2.0 + 0.2 * i) + phase) : 0.0;
        final sad = sadStyles[i % 5];
        bones = buildHuman(HumanPose(
          pelvis: Vec3(x + (p == WallPose.idle ? (0.015 + 0.01 * (i % 3)) * math.sin(time * (0.7 + 0.15 * i) + phase) : 0),
              (0.96 + breath - (p == WallPose.despair && sad == ArmStyle.knees ? 0.12 : 0)) * setup.wallScale + lift,
              FreeKickSetup.wallDistance),
          crouch: switch (p) {
            WallPose.flinch => 0.22 + 0.08 * (i % 2),
            WallPose.despair when sad == ArmStyle.knees => 0.45,
            _ => 0.05,
          },
          lean: p == WallPose.despair && sad == ArmStyle.knees ? 0.45 : 0,
          arms: switch (p) {
            WallPose.idle || WallPose.flinch => ArmStyle.guard,
            WallPose.despair => sad,
            WallPose.cheer => happyStyles[i % 5],
          },
          handLift: lifts[i % 5],
          elbowOut: elbows[i % 5],
          // Baş: beklerken etrafa bakınır, top gelince yana kaçırır.
          headTurn: switch (p) {
            WallPose.flinch => (i.isEven ? 0.05 : -0.05),
            WallPose.idle => 0.015 * math.sin(time * 0.5 + i * 2.1),
            _ => 0,
          },
          mouth: switch (p) {
            WallPose.cheer => 1,
            WallPose.despair => -1,
            WallPose.flinch => 0.4,
            WallPose.idle => 0,
          },
          eyes: p == WallPose.flinch ? 0.55 : (p == WallPose.cheer ? 1.15 : 1),
        ),
            height: setup.lizardWall ? FreeKickSetup.lizardHeight : FreeKickSetup.wallPlayerHeight(i) * setup.wallScale,
            shape: setup.lizardWall ? BodyShape.lizard : BodyShape.human);
      }
      wall[i].setPose(bones, h);
    }
  }

  double? _outcomeAt;

  WallPose _currentWallPose() {
    if (outcome != null) _outcomeAt ??= time;
    if (!kicked) return WallPose.idle;
    return switch (outcome) {
      Outcome.goal => WallPose.despair,
      Outcome.wall || Outcome.saved || Outcome.miss || Outcome.post => WallPose.cheer,
      null => (ball.pos.z > FreeKickSetup.wallDistance - 4 &&
              ball.pos.z < FreeKickSetup.wallDistance + 2)
          ? WallPose.flinch
          : WallPose.idle,
    };
  }

  // ---------- Çarpışmalar ----------

  BallState _collideBodies(BallState s) {
    final r = setup.ballRadius;
    for (var pi = 0; pi < posts.length; pi++) {
      final c = sphereVsBone(s.pos, r, posts[pi]);
      if (c != null) {
        final speed = -(s.vel.dot(c.normal));
        if (speed > 0.5 && (postHits.isEmpty || time - postHits.last.time > 0.05)) {
          postHits.add(PostHit(pi, time, speed, s.pos));
        }
        // Lastik direk: top sertçe geri fırlar.
        s = _bounce(s, c, restitution: setup.pranks.contains(Prank.rubberPosts) ? 1.5 : 0.62, friction: 0.1);
        _touchedPost = true;
        _register(Touch.post, s.pos);
      }
    }
    // Balonlar: topa değen balon patlar, top biraz yavaşlar ve sapar.
    for (final b in balloons) {
      if (b.popped) continue;
      final c = b.at(time), d = s.pos - c;
      if (d.length < r + b.radius) {
        b.popped = true;
        balloonPops.add(c);
        final n = d.length > 1e-6 ? d * (1 / d.length) : const Vec3(0, 1, 0);
        s = s.copyWith(vel: s.vel * 0.82 + n * 1.2);
      }
    }
    for (final k in keepers) {
      final ck = k.body.touch(s.pos, r);
      if (ck == null) continue;
      if (outcome == null) {
        final glove = ck.bone.part == Part.hand;
        if (_catchable(k, s, ck)) {
          // Tuttu: top iki elin arasına oturur.
          caught = true;
          _holder = k;
          k.holding = true;
          _register(Touch.keeper, s.pos);
          outcome = Outcome.saved;
          _deadAt = time;
          return BallState(pos: k.holdPoint, vel: Vec3.zero);
        }
        // Çeldi: eldiven topu emer ve dışarı doğru iter; vücut daha çok sektirir.
        s = _bounce(s, ck, restitution: glove ? 0.35 : 0.5, friction: 0.3);
        if (glove) {
          final out = s.pos.x >= k.pelvis.x ? 1.0 : -1.0;
          s = s.copyWith(vel: s.vel + Vec3(out * 2.5, 1.2, 0));
        }
        _register(Touch.keeper, s.pos);
      } else {
        s = _bounce(s, ck, restitution: 0.4, friction: 0.3);
      }
    }
    for (final b in wall) {
      final cw = b.touch(s.pos, r);
      if (cw != null) {
        s = _bounce(s, cw, restitution: 0.45, friction: 0.25);
        _register(Touch.wall, s.pos);
      }
    }
    return s;
  }

  /// Top iki ele birden ulaşıyor ve yeterince yavaş mı? (Tutulabilir mi?)
  bool _catchable(Keeper keeper, BallState s, Contact c) {
    final hl = keeper.body.bones[5].a, hr = keeper.body.bones[8].a;
    const reach = 0.36;
    if (s.pos.z > keeper.z + 0.15) return false; // top kalecinin arkasına geçmişse tutamaz
    if (s.pos.distanceTo(hl) > reach || s.pos.distanceTo(hr) > reach) return false;
    final rel = (s.vel - c.colliderVelocity).length;
    return rel < setup.keeper.catchSpeed;
  }

  void _register(Touch kind, Vec3 at) {
    if (firstTouch == Touch.none && outcome == null) firstTouch = kind;
    lastImpactKind = kind;
    lastImpactAt = at;
  }

  /// Hareketli bir yüzeye çarpan topun sekmesi (göreli hıza göre).
  BallState _bounce(BallState s, Contact c,
      {required double restitution, required double friction}) {
    final pos = s.pos + c.normal * c.depth;
    final rel = s.vel - c.colliderVelocity;
    final vn = rel.dot(c.normal);
    if (vn >= 0) return s.copyWith(pos: pos);
    final normalPart = c.normal * vn;
    final tangent = rel - normalPart;
    final newRel = tangent * (1 - friction) - normalPart * restitution;
    lastImpact = math.max(lastImpact, -vn);
    return BallState(pos: pos, vel: newRel + c.colliderVelocity, spin: s.spin * 0.4);
  }

  /// File: içeri giren topu yumuşakça tutar; dışarıdan yan fileye çarpanı sektirir.
  BallState _collideNet(BallState s) {
    final hw = setup.goalHW;
    const gh = FreeKickSetup.goalHeight;
    const nd = FreeKickSetup.netDepth;
    final r = setup.ballRadius;
    final d = setup.distance, gx = setup.goalX;
    var p = s.pos, v = s.vel;
    final inDepth = p.z > d && p.z < d + nd + r;
    final inside = (p.x - gx).abs() < hw && p.y < gh;
    if (inDepth && inside) {
      if (p.z > d + nd - r && v.z > 0) {
        p = Vec3(p.x, p.y, d + nd - r);
        v = Vec3(v.x * 0.35, v.y * 0.35, -v.z * 0.12);
      }
      if ((p.x - gx).abs() > hw - r && v.x * (p.x - gx) > 0) {
        p = Vec3(gx + (p.x - gx).sign * (hw - r), p.y, p.z);
        v = Vec3(-v.x * 0.15, v.y * 0.5, v.z * 0.5);
      }
      if (p.y > gh - r && v.y > 0) {
        p = Vec3(p.x, gh - r, p.z);
        v = Vec3(v.x * 0.5, -v.y * 0.15, v.z * 0.5);
      }
    } else if (inDepth && p.y < gh) {
      // Yan file dışarıdan: top dışarı seker.
      final outside = (p.x - gx).abs() - hw;
      if (outside > 0 && outside < r && v.x * (p.x - gx) < 0) {
        p = Vec3(gx + (p.x - gx).sign * (hw + r), p.y, p.z);
        v = Vec3(-v.x * 0.2, v.y * 0.5, v.z * 0.6);
      }
    } else if (inDepth && (p.x - gx).abs() < hw && p.y > gh && p.y < gh + r && v.y < 0) {
      // Üst fileye üstten düşen top.
      p = Vec3(p.x, gh + r, p.z);
      v = Vec3(v.x * 0.6, -v.y * 0.2, v.z * 0.6);
    }
    return s.copyWith(pos: p, vel: v);
  }

  /// Zemin: sekme, sürtünme, yuvarlanma.
  /// O anki rüzgâr. Fırtına şakasında yön ve güç uçuş boyunca değişir (yana 6 m/sn'ye dek).
  Vec3 windAt(double t) => setup.pranks.contains(Prank.storm)
      ? Vec3(6.5 * math.sin(2.2 * t + setup.ballX), 0, 1.5 * math.cos(1.4 * t))
      : setup.wind;

  /// Işınlanan baraj: vuruştan hemen sonra barajın kaydığı mesafe (x).
  double wallShift = 0;

  BallState _ground(BallState s, double h) {
    final r = setup.ballRadius;
    if (s.pos.y > r) return s;
    var v = s.vel;
    final ice = setup.pranks.contains(Prank.ice);
    if (v.y < -0.4) {
      // Buzda top zıplamaz, hızını kaybetmeden kayar.
      v = ice ? Vec3(v.x * 0.99, -v.y * 0.1, v.z * 0.99) : Vec3(v.x * 0.88, -v.y * 0.55, v.z * 0.88);
    } else {
      final k = math.max(0.0, 1 - (ice ? 0.06 : 1.1) * h);
      v = Vec3(v.x * k, 0, v.z * k);
    }
    return BallState(pos: s.pos.withY(r), vel: v, spin: s.spin * 0.995);
  }

  // ---------- Sonuç ----------

  void _checkGoal() {
    if (outcome != null) return;
    final hw = setup.goalHW;
    const gh = FreeKickSetup.goalHeight;
    final r = setup.ballRadius;
    final p = ball.pos;
    // Top çizgiyi TAMAMEN geçtiyse gol.
    if (p.z >= setup.distance + r && (p.x - setup.goalX).abs() < hw && p.y < gh) {
      outcome = Outcome.goal;
      for (final k in keepers) {
        k.sad = true;
      }
      offThePost = _touchedPost;
      topCorner = _isTopCorner(_crossing());
      _deadAt = time;
    }
  }

  /// Topun kale çizgisini geçtiği nokta (izden).
  Vec3 _crossing() {
    final d = setup.distance;
    for (var i = 1; i < trail.length; i++) {
      if (trail[i].z >= d && trail[i - 1].z < d) {
        final a = trail[i - 1], b = trail[i];
        return a.lerp(b, (d - a.z) / (b.z - a.z));
      }
    }
    return ball.pos;
  }

  bool _isTopCorner(Vec3 p) =>
      p.y > 1.75 && (p.x - setup.goalX).abs() > setup.goalHW - 0.85;

  void _checkDead() {
    if (outcome != null) return;
    final p = ball.pos, v = ball.vel;
    final d = setup.distance;
    final hw = setup.goalHW;
    const gh = FreeKickSetup.goalHeight;
    final behind = p.z > d + 0.3 && !((p.x - setup.goalX).abs() < hw && p.y < gh);
    final wide = p.x.abs() > 25 || p.z > d + 6;
    final bouncedBack = firstTouch != Touch.none && v.z < -0.5 && p.z < d - 0.6;
    final stopped = v.length < 0.8 && p.y < 0.2;
    if (behind || wide || bouncedBack || stopped || flightTime > maxTime - 0.5) {
      outcome = switch (firstTouch) {
        Touch.keeper => Outcome.saved,
        Touch.wall => Outcome.wall,
        Touch.post => Outcome.post,
        Touch.none => Outcome.miss,
      };
      _deadAt = time;
      for (final k in keepers) {
        k.cheering = outcome == Outcome.saved && !caught;
      }
    }
  }

  void _visualSpin(double h) {
    spinAngle += ball.spin.y * h;
    final ground = Vec3(ball.vel.x, 0, ball.vel.z).length;
    rollAngle += ground / setup.ballRadius * h * 0.25;
  }
}

/// Direğe bir çarpma: hangi direk (0 sol, 1 sağ, 2 üst), ne zaman, ne hızla, nerede.
class PostHit {
  final int post;
  final double time;
  final double speed;
  final Vec3 at;
  const PostHit(this.post, this.time, this.speed, this.at);

  bool get crossbar => post == 2;
}
