import 'dart:math' as math;

import 'ball.dart';
import 'body.dart';
import 'vec3.dart';

/// Kalecinin yeteneği. Stadyumlar ilerledikçe artar.
class KeeperSkill {
  /// Vuruştan sonra hareket etmeden önce bekleme (sn).
  final double reaction;

  /// Uçuş hızı (m/sn): leğenin dalış sırasındaki ortalama hızı.
  final double diveSpeed;

  /// Leğen kemiği yana en çok bu kadar gidebilir (m). Eller kol boyu kadar ötesine uzanır.
  final double maxDive;

  /// Elleri topa doğru ne kadar hızlı uzatır (m/sn).
  final double handSpeed;

  const KeeperSkill({
    this.reaction = 0.32,
    this.diveSpeed = 5.5,
    this.maxDive = 1.7,
    this.handSpeed = 7,
  });
}

/// Kalecinin hareketi. Görünen vücut ile çarpışan vücut aynıdır:
/// top yalnızca eldivene, kola, gövdeye ya da bacağa gerçekten değerse kurtarılır.
///
/// Kaleci topun gideceği yeri DÜZ ÇİZGİYLE (yerçekimini bilerek ama falsoyu
/// bilmeden) tahmin eder, uçuşun ortasında bir kez düzeltir. Son anda elleri
/// topun gerçek yerine uzanır, ama vücudu yanlış yerdeyse yetişemez.
class Keeper {
  final KeeperSkill skill;
  final double homeX;

  /// Kalecinin durduğu derinlik (kale çizgisinin biraz önü).
  final double z;

  final Body body = Body();

  // Durum
  Vec3 _pelvis;
  double _roll = 0;
  double _crouch = 0.35;
  Vec3? _handL, _handR;

  // Dalış planı
  Vec3? _from, _to;
  double _rollFrom = 0, _rollTo = 0;
  double _planStart = 0, _planTime = 0.4;
  bool _corrected = false;
  bool _falling = false;
  double _side = 0;

  /// Sevinç ya da gol sonrası duruş (yalnızca görsel; top ölünce).
  bool cheering = false;

  static const double standPelvis = 0.92;

  Keeper({required this.skill, required this.homeX, required this.z})
      : _pelvis = Vec3(homeX, standPelvis, z) {
    _pose(0, 0);
  }

  bool get diving => _to != null;
  double get roll => _roll;
  Vec3 get pelvis => _pelvis;

  /// Bekleyiş: parmak ucunda hafifçe yaylanır.
  void idle(double time, double dt) {
    if (diving) return;
    final bob = 0.025 * (math.sin(time * 7) + 1);
    _pelvis = Vec3(homeX, standPelvis - 0.06 + bob, z);
    _crouch = 0.35;
    _pose(time, dt);
  }

  /// Uçuş sırasında bir adım.
  void step(double time, double dt, BallState ball, {required bool ballLive}) {
    if (time >= skill.reaction && ballLive) {
      final needPlan = _to == null || (!_corrected && ball.pos.z > z * 0.6);
      if (needPlan && ball.vel.z > 0.5 && ball.pos.z < z) {
        if (_to != null) _corrected = true;
        _plan(time, _predict(ball));
      }
    }

    if (_to != null) {
      final tau = ((time - _planStart) / _planTime).clamp(0.0, 1.0);
      final e = 1 - math.pow(1 - tau, 2.2).toDouble(); // hızlı başla, yavaşla
      _pelvis = _from!.lerp(_to!, e);
      _roll = _rollFrom + (_rollTo - _rollFrom) * e;
      _crouch = 0.35 * (1 - e);
      // Dalış bitince yere düşer.
      if (tau >= 1 && _rollTo.abs() > 0.6) _falling = true;
    }
    if (_falling) {
      final fallY = math.max(0.24, _pelvis.y - 3.0 * dt);
      _pelvis = Vec3(_pelvis.x, fallY, _pelvis.z);
      final target = _side * 1.45;
      _roll += (target - _roll) * math.min(1, dt * 6);
    }

    // Eller: önce tahmin edilen noktaya, top yaklaşınca topun kendisine uzanır.
    final dist = (ball.pos.z - z).abs();
    final Vec3 aim;
    if (!ballLive) {
      aim = _pelvis + const Vec3(0, 0.9, -0.3);
    } else if (dist < 2.5) {
      aim = ball.pos;
    } else {
      aim = _to == null ? _pelvis + const Vec3(0, 0.4, -0.4) : _predict(ball);
    }
    _moveHands(aim, dt, ballLive);
    _pose(time, dt);
  }

  /// Top öldükten sonra: kurtardıysa sevinir, değilse dalıştan yere iner.
  void settle(double time, double dt) {
    if (_falling || diving) {
      final fallY = math.max(0.24, _pelvis.y - 3.0 * dt);
      _pelvis = Vec3(_pelvis.x, fallY, _pelvis.z);
      if (_rollTo.abs() > 0.6) _roll += (_side * 1.45 - _roll) * math.min(1, dt * 6);
    }
    _pose(time, dt);
  }

  /// Topun kalecinin düzlemine geleceği yer (falso bilinmez, yerçekimi bilinir).
  Vec3 _predict(BallState b) {
    final t = math.max(0.0, (z - b.pos.z) / b.vel.z);
    final y = b.pos.y + b.vel.y * t - 0.5 * BallPhysics.g * t * t;
    return Vec3(b.pos.x + b.vel.x * t, math.max(BallPhysics.radius, y), z);
  }

  void _plan(double time, Vec3 target) {
    final lateral = target.x - _pelvis.x;
    _side = lateral >= 0 ? 1.0 : -1.0;
    final l = lateral.abs();
    Vec3 to;
    double rollTo;
    if (l < 0.45) {
      // Topa yakın: dalış yok. Yüksekse zıplar, alçaksa çöker.
      rollTo = 0;
      final py = (target.y - 1.15).clamp(0.55, 1.45);
      to = Vec3(target.x, py, z);
    } else {
      // Gövde hedefe doğru yatar; eller kol boyu kadar ötede.
      rollTo = _side * math.atan2(l, math.max(0.15, target.y - 0.1)).clamp(0.0, 1.5);
      final u = Vec3(math.sin(rollTo), math.cos(rollTo), 0);
      to = target - u * 1.2;
      to = Vec3(to.x, to.y.clamp(0.28, 1.55), z);
    }
    // Yetenek sınırı: leğen başlangıçtan en fazla maxDive yana gider.
    final maxX = skill.maxDive;
    to = Vec3((to.x - homeX).clamp(-maxX, maxX) + homeX, to.y, z);

    _from = _pelvis;
    _to = to;
    _rollFrom = _roll;
    _rollTo = rollTo;
    _planStart = time;
    _planTime = math.max(0.28, (to - _pelvis).length / skill.diveSpeed);
    _falling = false;
  }

  void _moveHands(Vec3 aim, double dt, bool live) {
    final maxStep = skill.handSpeed * dt;
    Vec3 approach(Vec3? from, Vec3 to) {
      if (from == null) return to;
      final d = to - from;
      final l = d.length;
      return l <= maxStep ? to : from + d * (maxStep / l);
    }

    // İki el topun iki yanında, eldiven genişliği kadar aralıklı.
    const gap = Vec3(0.11, 0, 0);
    _handL = approach(_handL ?? body.bones[5].a, aim - gap);
    _handR = approach(_handR ?? body.bones[8].a, aim + gap);
  }

  void _pose(double time, double dt) {
    final pose = HumanPose(
      pelvis: _pelvis,
      roll: _roll,
      crouch: _crouch,
      handL: !cheering && diving ? _handL : null,
      handR: !cheering && diving ? _handR : null,
      arms: cheering ? ArmStyle.up : ArmStyle.ready,
    );
    body.setPose(buildHuman(pose, height: 1.88, keeper: true), dt);
  }
}
