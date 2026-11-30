import 'dart:math' as math;

import 'vec3.dart';

/// Topun fiziği: yerçekimi, hava direnci, Magnus (falso) kuvveti.
/// Saf Dart; Flutter/Flame'e bağlı değil, birim testleriyle doğrulanır.
class BallPhysics {
  BallPhysics._();

  static const double g = 9.81;
  static const double radius = 0.11; // m
  static const double mass = 0.43; // kg
  static const double airDensity = 1.2; // kg/m³
  static const double dragCoefficient = 0.25;
  static const double spinDecaySeconds = 4.0;

  static final double _area = math.pi * radius * radius;

  /// a_sürtünme = -kDrag · |v| · v
  static final double kDrag = 0.5 * airDensity * _area * dragCoefficient / mass;

  /// a_Magnus = kMagnus · (ω × v)
  /// Oyun hissi için gerçek değerin 1.6 katı: çizilen falsolar daha belirgin olsun.
  static const double magnusBoost = 1.6;
  static final double kMagnus =
      0.5 * airDensity * _area * radius / mass * magnusBoost;

  /// Sabit adımlı (yarı örtük Euler) tek adım.
  static BallState step(BallState s, double dt, {Vec3 wind = Vec3.zero}) {
    final rel = s.vel - wind;
    final speed = rel.length;
    final acc = const Vec3(0, -g, 0) -
        rel * (kDrag * speed) +
        s.spin.cross(rel) * kMagnus;
    final vel = s.vel + acc * dt;
    return BallState(
      pos: s.pos + vel * dt,
      vel: vel,
      spin: s.spin * math.exp(-dt / spinDecaySeconds),
    );
  }
}

class BallState {
  final Vec3 pos;
  final Vec3 vel;

  /// Açısal hız (rad/sn). y bileşeni = yan falso: (+) top sağa döner.
  final Vec3 spin;

  const BallState({required this.pos, required this.vel, this.spin = Vec3.zero});

  BallState copyWith({Vec3? pos, Vec3? vel, Vec3? spin}) => BallState(
        pos: pos ?? this.pos,
        vel: vel ?? this.vel,
        spin: spin ?? this.spin,
      );
}

/// Oyuncunun vuruşu: başlangıç hızı + yan falso.
class Shot {
  final Vec3 velocity;
  final double sideSpin;
  const Shot(this.velocity, this.sideSpin);

  double get speed => velocity.length;

  @override
  String toString() => 'Shot($velocity, spin ${sideSpin.toStringAsFixed(1)})';
}
