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

  /// Falsoyu ne kadar okur (0: hiç, 1: tamamen). Düşükse falsolu top kaleciyi şaşırtır.
  final double read;

  /// Bu hızdan (m/sn) yavaş gelen, iki ele birden ulaşan top tutulur; hızlısı çelinir.
  final double catchSpeed;

  const KeeperSkill({
    this.reaction = 0.3,
    this.diveSpeed = 5.6,
    this.maxDive = 1.7,
    this.handSpeed = 9,
    this.read = 0.3,
    this.catchSpeed = 21,
  });
}

/// Kalecinin hareketi. Görünen vücut ile çarpışan vücut aynıdır:
/// top yalnızca eldivene, kola, gövdeye ya da bacağa gerçekten değerse kurtarılır.
///
/// - **Pozisyon:** Topla iki direk arasındaki açının ortasına (açıortay) durur,
///   baraj varsa uzak direğe doğru biraz kayar.
/// - **Tahmin:** Topun yolunu hava direnciyle hesaplar; falsoyu yalnızca [KeeperSkill.read]
///   kadar okur. Uçuş sırasında iki kez yeniden tahmin eder.
/// - **Eller:** Topun kaleci düzlemine geleceği yere uzanır; top iki ele birden
///   yavaşça gelirse **tutar** ve göğsüne çeker, hızlıysa **çeler**.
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
  int _plans = 0;
  bool _falling = false;
  double _side = 0;

  /// Topu tuttu mu? (Tuttuysa top ellerindedir.)
  bool holding = false;

  /// Sevinç duruşu (yalnızca görsel; top ölünce).
  bool cheering = false;

  /// Gol yedi (yüz ifadesi için).
  bool sad = false;

  static const double standPelvis = 0.92;

  Keeper({required this.skill, required this.homeX, required this.z})
      : _pelvis = Vec3(homeX, standPelvis, z) {
    _pose(0, 0);
  }

  bool get diving => _to != null;
  double get roll => _roll;
  Vec3 get pelvis => _pelvis;

  /// Tutulan topun yeri: iki elin ortası.
  Vec3 get holdPoint => (body.bones[5].a + body.bones[8].a) * 0.5 + const Vec3(0, 0, -0.04);

  /// Açıortay pozisyonu: topla iki direğin oluşturduğu açının ortası.
  static double bisectorX(double ballX, double distance, double halfWidth, double keeperZ,
      {bool wall = false}) {
    final lx = -halfWidth - ballX, rx = halfWidth - ballX;
    final ll = math.sqrt(lx * lx + distance * distance), rl = math.sqrt(rx * rx + distance * distance);
    final dx = lx / ll + rx / rl, dz = distance / ll + distance / rl;
    var x = ballX + dx * keeperZ / dz;
    // Baraj yakın direği kapatır; kaleci uzak direğe doğru biraz kayar.
    if (wall) x += (ballX <= 0 ? 1 : -1) * 0.35;
    return x.clamp(-1.6, 1.6);
  }

  /// Bekleyiş: parmak ucunda hafifçe yaylanır.
  void idle(double time, double dt, {bool pose = true}) {
    if (diving) return;
    final bob = 0.025 * (math.sin(time * 7) + 1);
    _pelvis = Vec3(homeX, standPelvis - 0.06 + bob, z);
    _crouch = 0.35;
    _maybePose(time, dt, pose);
  }

  // İskelet her alt adımda değil, gerektiğinde kurulur; aradaki süre birikir.
  double _poseAcc = 0;
  void _maybePose(double time, double dt, bool pose) {
    _poseAcc += dt;
    if (!pose) return;
    _pose(time, _poseAcc);
    _poseAcc = 0;
  }

  /// Uçuş sırasında bir adım. [ball] canlı top; [wind] rüzgâr (tahmin için).
  void step(double time, double dt, BallState ball,
      {required bool ballLive, Vec3 wind = Vec3.zero, bool pose = true}) {
    if (time >= skill.reaction && ballLive && !holding) {
      // İlk plan tepki süresinde; sonra topun yolunun %40 ve %70'inde düzeltme.
      final progress = ball.pos.z / z;
      final want = _plans == 0 || (_plans == 1 && progress > 0.4) || (_plans == 2 && progress > 0.7);
      if (want && ball.vel.z > 0.5 && ball.pos.z < z) {
        _plans++;
        _plan(time, _predict(ball, wind));
      }
    }

    if (_to != null) {
      final tau = ((time - _planStart) / _planTime).clamp(0.0, 1.0);
      final e = 1 - math.pow(1 - tau, 2.2).toDouble(); // hızlı başla, yavaşla
      _pelvis = _from!.lerp(_to!, e);
      _roll = _rollFrom + (_rollTo - _rollFrom) * e;
      _crouch = 0.35 * (1 - e);
      if (tau >= 1 && _rollTo.abs() > 0.6) _falling = true;
    }
    if (_falling) _fall(dt);

    // Eller: top tutulduysa göğse; değilse topun kaleci düzlemine geleceği yere.
    final Vec3 aim;
    if (holding) {
      aim = _pelvis + Vec3(math.sin(_roll) * 0.45, math.cos(_roll) * 0.45, -0.22);
    } else if (!ballLive) {
      aim = _pelvis + const Vec3(0, 0.9, -0.3);
    } else if (_to == null) {
      aim = _pelvis + const Vec3(0, 0.4, -0.4);
    } else {
      aim = _lead(ball);
    }
    _moveHands(aim, dt);
    _maybePose(time, dt, pose);
  }

  /// Top öldükten sonra: dalıştan yere iner; tuttuysa top göğsünde kalır.
  void settle(double time, double dt, {bool pose = true}) {
    if (_falling || diving) _fall(dt);
    if (holding) {
      _moveHands(_pelvis + Vec3(math.sin(_roll) * 0.45, math.cos(_roll) * 0.45, -0.22), dt);
    }
    _maybePose(time, dt, pose);
  }

  void _fall(double dt) {
    final fallY = math.max(0.24, _pelvis.y - 3.0 * dt);
    _pelvis = Vec3(_pelvis.x, fallY, _pelvis.z);
    if (_rollTo.abs() > 0.6) _roll += (_side * 1.45 - _roll) * math.min(1, dt * 6);
  }

  /// Topun kalecinin düzlemine geleceği yer: hava direnciyle ve falsonun
  /// [KeeperSkill.read] kadarıyla hesaplanır.
  Vec3 _predict(BallState b, Vec3 wind) {
    var s = BallState(pos: b.pos, vel: b.vel, spin: b.spin * skill.read);
    const h = 1 / 120;
    for (var i = 0; i < 400 && s.pos.z < z; i++) {
      final n = BallPhysics.step(s, h, wind: wind);
      if (n.pos.z >= z) {
        final k = (z - s.pos.z) / (n.pos.z - s.pos.z);
        final p = s.pos.lerp(n.pos, k);
        return Vec3(p.x, math.max(BallPhysics.radius, p.y), z);
      }
      s = n;
      if (s.vel.z <= 0) break;
    }
    return Vec3(s.pos.x, math.max(BallPhysics.radius, s.pos.y), z);
  }

  /// Ellerin hedefi: topun şu anki hızıyla kaleci düzlemine varacağı nokta (yakın mesafe).
  Vec3 _lead(BallState b) {
    if (b.vel.z <= 0.5) return b.pos;
    final t = ((z - b.pos.z) / b.vel.z).clamp(0.0, 0.5);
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
      // Topa yakın: dalış yok. Göğüs hizasında ayakta kalır, yüksekse zıplar, alçaksa çöker.
      rollTo = 0;
      final py = target.y > 2.0
          ? (standPelvis + (target.y - 2.0) * 1.1).clamp(standPelvis, 1.5)
          : (target.y < 0.55 ? 0.62 : standPelvis);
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
    _planTime = math.max(0.22, (to - _pelvis).length / skill.diveSpeed);
    _falling = false;
  }

  void _moveHands(Vec3 aim, double dt) {
    final maxStep = skill.handSpeed * dt;
    Vec3 approach(Vec3 from, Vec3 to) {
      final d = to - from;
      final l = d.length;
      return l <= maxStep ? to : from + d * (maxStep / l);
    }

    // İki el topun iki yanında, eldiven genişliği kadar aralıklı (gövde eğikse eğik).
    final gap = Vec3(math.cos(_roll), -math.sin(_roll), 0) * 0.1;
    _handL = approach(_handL ?? body.bones[5].a, aim - gap);
    _handR = approach(_handR ?? body.bones[8].a, aim + gap);
  }

  void _pose(double time, double dt) {
    final reach = (diving || holding) && !cheering;
    final pose = HumanPose(
      pelvis: _pelvis,
      roll: _roll,
      crouch: _crouch,
      handL: reach ? _handL : null,
      handR: reach ? _handR : null,
      arms: cheering ? ArmStyle.up : ArmStyle.ready,
      // Uçarken bağırır, tutunca/kurtarınca sevinir, gol yiyince somurtur.
      mouth: sad ? -1 : (cheering || holding ? 1 : (diving ? 0.7 : 0)),
      eyes: diving && !holding ? 1.2 : 1,
    );
    body.setPose(buildHuman(pose, height: 1.88, keeper: true), dt);
  }
}
