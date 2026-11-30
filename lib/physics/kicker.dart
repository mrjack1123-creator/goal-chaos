import 'dart:math' as math;

import 'body.dart';
import 'vec3.dart';

/// Şutu atan oyuncu. Topun sol arkasında bekler; çizgi bitince koşup
/// sağ ayağıyla vurur, vuruştan sonra ayağını savurur, sonra sonuca göre
/// sevinir ya da elleri başında kalır. Yalnızca görünüştür (topa çarpmaz):
/// top, vuruş anında [FlightSim.kick] ile yola çıkar.
class Kicker {
  /// Topun yeri ve kameranın sağ/ileri yönleri (yerde).
  final Vec3 ball;
  final Vec3 right, forward;

  /// Koşunun başından topa vuruşa kadar geçen süre (sn).
  static const double runTime = 0.58;

  /// Koşudan önceki hazırlık (geriye yaslanıp çökme) süresi.
  static const double windUp = 0.12;

  final Body body = Body();

  KickerState state = KickerState.ready;
  double _t = 0;

  /// Vuruştan sonra yerdeki konumu (sonucu görmeyi engellemesin diye kenara koşar).
  Vec3? _pos;
  double _since = 0;

  Kicker({required this.ball, required this.right, required this.forward}) {
    _pose(0, 0);
  }

  /// Koşu başladı mı / top vuruldu mu?
  bool get running => state == KickerState.running;
  bool get kicked => state.index >= KickerState.follow.index;

  void startRun() {
    if (state != KickerState.ready) return;
    state = KickerState.running;
    _t = 0;
  }

  /// İlerletir; topa değdiği anda true döner (bir kez).
  bool advance(double dt, double time) {
    _t += dt;
    if (kicked) _since += dt;
    var contact = false;
    if (state == KickerState.running && _t >= runTime) {
      state = KickerState.follow;
      _t = 0;
      _since = 0;
      contact = true;
    }
    _pose(time, dt);
    return contact;
  }

  void react({required bool happy}) {
    if (state.index < KickerState.follow.index) return;
    state = happy ? KickerState.celebrate : KickerState.despair;
  }

  // Yön: kaleye bakar. İskelette yüz yerel −z'dir; dönüş sonrası dünyadaki yüz yönü
  // (sin yaw, 0, −cos yaw) olur, bunu [forward]'a eşitleyen açı budur.
  double get _yaw => math.atan2(forward.x, -forward.z);

  Vec3 _at(double side, double fwd) => ball + right * side + forward * fwd;

  void _pose(double time, double dt) {
    final yaw = _yaw;
    final start = _at(-0.62, -1.45), plant = _at(-0.34, -0.3);
    // Vuruştan sonra ekranın soluna, görüşü kapatmayacak yere koşar.
    final away = _at(-1.4, 0.25);
    HumanPose pose;
    switch (state) {
      case KickerState.ready:
        // Hazır bekleyiş: hafif öne eğik, ağırlık bir ayaktan ötekine.
        final b = 0.012 * math.sin(time * 2.4);
        pose = HumanPose(
          pelvis: start + Vec3(0, 0.95 + b, 0),
          yaw: yaw,
          lean: 0.12,
          legL: -0.1,
          legR: 0.12,
          kneeL: 0.15,
          kneeR: 0.1,
          arms: ArmStyle.guard,
          handL: start + right * 0.32 + Vec3(0, 0.95, 0) + forward * 0.05,
          handR: start - right * 0.32 + Vec3(0, 0.95, 0) + forward * 0.05,
        );
      case KickerState.running:
        // Hazırlık: geriye yaslanır, dizler bükülür, kollar açılır; sonra fırlar.
        final wind = (_t / windUp).clamp(0.0, 1.0);
        final prep = _t < windUp ? math.sin(wind * math.pi / 2) : math.max(0.0, 1 - (_t - windUp) / 0.08);
        final u = ((_t - windUp) / (runTime - windUp)).clamp(0.0, 1.0);
        // Koşu: hızlanarak topa yaklaşır, adımlar sıklaşır, son adımda vuruş.
        final pos = start.lerp(plant, u * u * (3 - 2 * u));
        final stride = math.sin(u * math.pi * 3.2);
        final bob = 0.04 * stride.abs();
        // Son %30: sol ayak basar, sağ ayak geriden öne savrulur.
        final kickPhase = ((u - 0.7) / 0.3).clamp(0.0, 1.0);
        final kickLeg = -1.1 + kickPhase * 1.9; // geriden öne
        pose = HumanPose(
          pelvis: pos + Vec3(0, 0.93 - bob - 0.06 * prep, 0) - forward * (0.08 * prep),
          yaw: yaw,
          lean: 0.22 - kickPhase * 0.12 - 0.35 * prep,
          mouth: kickPhase > 0.5 ? 0.6 : 0,
          roll: -0.12 * kickPhase,
          // Kişinin sağ bacağı yerelde "L" tarafındadır (kaleye bakarken).
          legL: kickPhase > 0 ? kickLeg : 0.55 * stride,
          kneeL: kickPhase > 0 ? 1.3 * (1 - kickPhase) + 0.2 : 0.6 + 0.4 * stride.abs(),
          legR: kickPhase > 0 ? -0.1 : -0.55 * stride,
          kneeR: kickPhase > 0 ? 0.25 : 0.6 + 0.4 * stride.abs(),
          handL: pos + right * 0.35 + Vec3(0, 1.2 + 0.2 * stride, 0) - forward * (0.25 * stride),
          handR: pos - right * (0.35 + 0.35 * kickPhase) + Vec3(0, 1.15 + 0.35 * kickPhase, 0) +
              forward * (0.25 * stride),
        );
      case KickerState.follow when _since < 0.5:
        // Vuruş sonrası: sağ ayak öne yukarı savrulur, sonra yere iner.
        final u = (_since / 0.5).clamp(0.0, 1.0);
        final swing = 0.8 + 0.6 * math.sin(math.min(1, u * 1.6) * math.pi / 2) - 1.2 * u * u;
        _pos = plant + forward * (0.15 * u);
        pose = HumanPose(
          pelvis: _pos! + Vec3(0, 0.93, 0),
          yaw: yaw,
          lean: -0.05 + 0.1 * u,
          roll: -0.12 * (1 - u),
          legL: swing,
          kneeL: 0.2,
          legR: -0.1,
          kneeR: 0.2,
          handL: plant + right * 0.4 + Vec3(0, 1.25, 0),
          handR: plant - right * 0.65 + Vec3(0, 1.45 - 0.3 * u, 0),
        );
      case KickerState.follow || KickerState.celebrate || KickerState.despair:
        // Kenara koşu, sonra sevinç ya da hayal kırıklığı.
        final from = _pos ?? plant;
        final d = away - from;
        final dist = d.length;
        final moving = dist > 0.05;
        final stepLen = math.min(dist, 3.2 * dt);
        _pos = moving ? from + d * (stepLen / dist) : from;
        final runYaw = moving ? math.atan2(d.x, -d.z) : yaw;
        final stride = moving ? math.sin(_since * 14) : 0.0;
        final happy = state == KickerState.celebrate;
        final sad = state == KickerState.despair;
        final hop = happy && !moving ? 0.18 * math.sin(_since * 9).abs() : 0.0;
        pose = HumanPose(
          pelvis: _pos! + Vec3(0, 0.94 + hop - 0.03 * stride.abs(), 0),
          yaw: runYaw,
          lean: sad ? 0.18 : (moving ? 0.15 : -0.08),
          legL: moving ? 0.6 * stride : (happy ? 0.2 * math.sin(_since * 9) : 0),
          legR: moving ? -0.6 * stride : (happy ? -0.2 * math.sin(_since * 9) : 0),
          kneeL: moving ? 0.5 + 0.5 * stride.abs() : 0.2,
          kneeR: moving ? 0.5 + 0.5 * stride.abs() : 0.2,
          arms: happy ? ArmStyle.up : (sad ? ArmStyle.head : ArmStyle.guard),
          mouth: happy ? 1 : (sad ? -1 : 0),
        );
    }
    body.setPose(buildHuman(pose, height: 1.84), dt);
  }
}

enum KickerState { ready, running, follow, celebrate, despair }
