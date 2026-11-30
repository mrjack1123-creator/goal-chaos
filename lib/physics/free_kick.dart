import 'dart:math' as math;

import 'ball.dart';
import 'vec3.dart';

/// Bir frikik pozisyonu: topun yeri, baraj, kaleci, rüzgâr.
/// Kale ağzının ortası x = 0, kale çizgisi z = [distance].
class FreeKickSetup {
  static const double goalHalfWidth = 3.66;
  static const double goalHeight = 2.44;
  static const double postRadius = 0.06;
  static const double netDepth = 1.2;
  static const double wallDistance = 9.15;
  static const double wallPlayerWidth = 0.55;
  static const double wallHeight = 1.85;

  /// Topun yana kayması (m); eksi = sol.
  final double ballX;

  /// Topun kale çizgisine uzaklığı (m).
  final double distance;
  final int wallCount;
  final double wallX;
  final Vec3 wind;
  final KeeperSkill keeper;

  /// Boss: barajda zürafa varsa onun sırası (-1 = yok).
  final int giraffeIndex;

  /// Zürafanın boynu ve başı bu yüksekliğe kadar topu keser (m).
  static const double giraffeHeight = 3.1;
  static const double giraffeNeckHalfWidth = 0.22;

  const FreeKickSetup({
    required this.ballX,
    required this.distance,
    required this.wallCount,
    required this.wallX,
    this.wind = Vec3.zero,
    this.keeper = const KeeperSkill(),
    this.giraffeIndex = -1,
  });

  bool get hasGiraffe => giraffeIndex >= 0 && giraffeIndex < wallCount;

  /// Barajı, topa yakın direği kapatacak biçimde yerleştirir (gerçek maçlardaki gibi).
  factory FreeKickSetup.standard({
    double ballX = -2.0,
    double distance = 22,
    int wallCount = 4,
    Vec3 wind = Vec3.zero,
    KeeperSkill keeper = const KeeperSkill(),
    bool giraffe = false,
  }) {
    final side = ballX <= 0 ? -1.0 : 1.0;
    final nearPost = side * goalHalfWidth;
    final lineAtWall = ballX + (nearPost - ballX) * wallDistance / distance;
    final wallX = lineAtWall - side * (wallCount * wallPlayerWidth / 2 - 0.25);
    return FreeKickSetup(
      ballX: ballX,
      distance: distance,
      wallCount: wallCount,
      wallX: wallX,
      wind: wind,
      keeper: keeper,
      // Zürafa barajın kaleye en yakın (iç) ucunda durur: üstten aşırtmayı keser.
      giraffeIndex: giraffe ? (side < 0 ? wallCount - 1 : 0) : -1,
    );
  }

  Vec3 get ballStart => Vec3(ballX, BallPhysics.radius, 0);

  double get wallHalfWidth => wallCount * wallPlayerWidth / 2;

  /// Barajdaki i. oyuncunun ortası (x).
  double wallPlayerX(int i) =>
      wallX + (i - (wallCount - 1) / 2) * wallPlayerWidth;
}

/// Kalecinin yeteneği. Stadyumlar ilerledikçe artar.
class KeeperSkill {
  /// Vuruştan sonra hareket etmeden önce bekleme (sn).
  final double reaction;

  /// Yana atlama hızı (m/sn).
  final double diveSpeed;

  /// Başlangıç yerinden en fazla ne kadar uzağa atlayabilir (m).
  final double maxDive;

  /// Gövde ortasından eline kadar uzanma (m).
  final double reach;

  const KeeperSkill({
    this.reaction = 0.32,
    this.diveSpeed = 5.5,
    this.maxDive = 2.2,
    this.reach = 0.95,
  });
}

enum Outcome { goal, saved, wall, post, miss }

/// Bir atışın uçuşunu adım adım hesaplar: baraj, kaleci, direkler, file, zemin.
class FlightSim {
  static const double dt = 1 / 120;
  static const double maxTime = 4.0;

  final FreeKickSetup setup;
  BallState ball;
  double time = 0;
  Outcome? outcome;

  /// Gol direğe çarpıp girdiyse.
  bool offThePost = false;

  /// Gol bir "doksan"a (üst köşe) girdiyse.
  bool topCorner = false;

  /// Topun geçtiği yerler (iz çizmek için).
  final List<Vec3> trail = [];

  // Kaleci
  late double keeperX;
  late final double _keeperHome;
  double? _keeperTarget;
  bool _keeperCorrected = false;
  double keeperLean = 0; // -1..1 atlama yönü/miktarı (çizim için)

  FlightSim(this.setup, Shot shot)
      : ball = BallState(
          pos: setup.ballStart,
          vel: shot.velocity,
          spin: Vec3(0, shot.sideSpin, 0),
        ) {
    _keeperHome = (-setup.ballX * 0.12).clamp(-1.0, 1.0);
    keeperX = _keeperHome;
    trail.add(ball.pos);
  }

  bool get finished => time >= maxTime || (outcome != null && _settled);
  double _settleTimer = 0;
  bool get _settled => _settleTimer > 1.4;

  /// [seconds] kadar ilerletir (içeride sabit adımlarla).
  void advance(double seconds) {
    var remaining = seconds;
    while (remaining > 1e-9 && !finished) {
      final h = math.min(dt, remaining);
      _step(h);
      remaining -= h;
    }
  }

  void _step(double h) {
    time += h;
    if (outcome != null) _settleTimer += h;

    _updateKeeper(h);

    final prev = ball;
    var next = BallPhysics.step(prev, h, wind: setup.wind);

    // Baraj düzlemi.
    if (outcome == null && setup.wallCount > 0) {
      final wz = FreeKickSetup.wallDistance;
      if (prev.pos.z < wz && next.pos.z >= wz) {
        final t = (wz - prev.pos.z) / (next.pos.z - prev.pos.z);
        final p = prev.pos.lerp(next.pos, t);
        final inWidth = (p.x - setup.wallX).abs() <
            setup.wallHalfWidth + BallPhysics.radius * 0.5;
        final low = p.y - BallPhysics.radius < FreeKickSetup.wallHeight;
        final neck = setup.hasGiraffe &&
            (p.x - setup.wallPlayerX(setup.giraffeIndex)).abs() <
                FreeKickSetup.giraffeNeckHalfWidth + BallPhysics.radius * 0.5 &&
            p.y - BallPhysics.radius < FreeKickSetup.giraffeHeight;
        if ((inWidth && low) || neck) {
          outcome = Outcome.wall;
          next = next.copyWith(
            pos: Vec3(p.x, p.y, wz - 0.05),
            vel: Vec3(next.vel.x * 0.4, next.vel.y * 0.3, -next.vel.z * 0.25),
            spin: next.spin * 0.3,
          );
        }
      }
    }

    // Kale çizgisi düzlemi.
    final gz = setup.distance;
    if (outcome == null && prev.pos.z < gz && next.pos.z >= gz) {
      final t = (gz - prev.pos.z) / (next.pos.z - prev.pos.z);
      final p = prev.pos.lerp(next.pos, t);
      next = _atGoalLine(p, next, gz);
    }

    // File: içeri giren top filede durur.
    if (outcome == Outcome.goal && next.pos.z > gz + FreeKickSetup.netDepth) {
      next = next.copyWith(
        pos: Vec3(next.pos.x, next.pos.y, gz + FreeKickSetup.netDepth),
        vel: Vec3(next.vel.x * 0.2, next.vel.y, -next.vel.z * 0.1),
      );
    }

    // Zemin sekmesi.
    if (next.pos.y < BallPhysics.radius) {
      next = next.copyWith(
        pos: Vec3(next.pos.x, BallPhysics.radius, next.pos.z),
        vel: Vec3(next.vel.x * 0.85, -next.vel.y * 0.45, next.vel.z * 0.85),
      );
    }

    // Kaçtıysa: kale çizgisini geçti ama gol değil.
    if (outcome == null && next.pos.z > gz + 2) outcome = Outcome.miss;

    ball = next;
    trail.add(ball.pos);
  }

  BallState _atGoalLine(Vec3 p, BallState next, double gz) {
    const r = BallPhysics.radius;
    const hw = FreeKickSetup.goalHalfWidth;
    const gh = FreeKickSetup.goalHeight;
    const pr = FreeKickSetup.postRadius;

    final ax = p.x.abs();
    final hitsPost = (ax - hw).abs() < r + pr && p.y < gh + r;
    final hitsBar = (p.y - gh).abs() < r + pr && ax < hw + r;

    if (hitsPost || hitsBar) {
      // İç yarıya çarptıysa içeri, dış yarıya çarptıysa dışarı sekme.
      final inside = hitsPost ? ax < hw : p.y < gh;
      if (inside && !_keeperCovers(p)) {
        outcome = Outcome.goal;
        offThePost = true;
        topCorner = _isTopCorner(p);
        return next.copyWith(vel: next.vel * 0.7);
      }
      outcome = Outcome.post;
      return next.copyWith(
        pos: Vec3(p.x, p.y, gz - 0.02),
        vel: Vec3(next.vel.x * 0.6, next.vel.y * 0.5, -next.vel.z * 0.4),
      );
    }

    final inMouth = ax < hw - r && p.y < gh - r;
    if (!inMouth) {
      outcome = Outcome.miss;
      return next;
    }
    if (_keeperCovers(p)) {
      outcome = Outcome.saved;
      return next.copyWith(
        pos: Vec3(p.x, p.y, gz - 0.3),
        vel: Vec3(next.vel.x * 0.2, 2.0, -next.vel.z * 0.15),
        spin: Vec3.zero,
      );
    }
    outcome = Outcome.goal;
    topCorner = _isTopCorner(p);
    return next;
  }

  static bool _isTopCorner(Vec3 p) =>
      p.y > 1.75 && p.x.abs() > FreeKickSetup.goalHalfWidth - 0.85;

  bool _keeperCovers(Vec3 p) {
    final k = setup.keeper;
    final dx = (p.x - keeperX).abs();
    // Ayakta: 2.25 m'ye kadar uzanır. Uzak köşeye atlarken boyu kısalır.
    final dive = (keeperX - _keeperHome).abs() / k.maxDive; // 0..1
    final topReach = 2.25 - 0.25 * dive;
    return dx < k.reach && p.y < topReach;
  }

  /// Kaleci, tepki süresinden sonra topun gideceği yeri DÜZ ÇİZGİYLE tahmin eder.
  /// Falsoyu hesaba katmaz; uçuşun ortasında bir kez düzeltme yapar.
  /// Bu yüzden falsolu vuruşlar kaleciyi şaşırtır.
  void _updateKeeper(double h) {
    final k = setup.keeper;
    if (outcome != null && outcome != Outcome.goal && outcome != Outcome.saved) {
      return;
    }
    if (time < k.reaction) return;
    final gz = setup.distance;
    final needsPrediction = _keeperTarget == null ||
        (!_keeperCorrected && ball.pos.z > gz * 0.6);
    if (needsPrediction && ball.vel.z > 0.1 && ball.pos.z < gz) {
      final tHit = (gz - ball.pos.z) / ball.vel.z;
      final predicted = ball.pos.x + ball.vel.x * tHit;
      if (_keeperTarget != null) _keeperCorrected = true;
      _keeperTarget = predicted.clamp(
        _keeperHome - k.maxDive,
        _keeperHome + k.maxDive,
      );
    }
    final target = _keeperTarget;
    if (target == null) return;
    final diff = target - keeperX;
    final move = k.diveSpeed * h;
    keeperX += diff.abs() <= move ? diff : move * diff.sign;
    keeperLean = ((keeperX - _keeperHome) / k.maxDive).clamp(-1.0, 1.0);
  }
}
