import 'dart:math' as math;
import 'dart:ui';

import 'free_kick.dart';
import 'vec3.dart';

/// Topun arkasındaki kamera. Top ile kale ortasını birleştiren doğrunun
/// gerisinde, biraz yukarıda durur ve kaleye bakar. Top her zaman ekranın
/// alt ortasında, kale üst ortasında görünür.
class Camera {
  static const double height = 3.2; // m
  static const double back = 6.0; // topun kaç m gerisinde

  /// Top ve kale ağzının ekrandaki dikey yerleri (ekran yüksekliğine oranla).
  static const double ballRow = 0.80;
  static const double goalRow = 0.27;

  final double width, screenHeight;
  final Vec3 pos;
  final double sinYaw, cosYaw;
  final double focal;
  final double principalY;

  Camera._(this.width, this.screenHeight, this.pos, this.sinYaw, this.cosYaw,
      this.focal, this.principalY);

  /// Serbest kamera (inceleme sayfaları için): [pos] noktasından [yaw] yönüne yatay bakar.
  factory Camera.look(Vec3 pos, double yaw, double w, double h, {double focalScale = 1.0}) =>
      Camera._(w, h, pos, math.sin(yaw), math.cos(yaw), h * focalScale, h * 0.5);

  /// Ana menü kamerası ("kahraman" kadrajı): şutçunun hemen arkasında, alçakta ve biraz sağında.
  /// Şutçu büyük, kale ve tribün arkada görünür; ekranın üst-orta bölümüne oturur.
  factory Camera.hero(FreeKickSetup s, double w, double h) {
    final ball = s.ballStart;
    final goal = Vec3(s.goalX, 0, s.distance);
    var dx = goal.x - ball.x, dz = goal.z - ball.z;
    final len = math.sqrt(dx * dx + dz * dz);
    dx /= len;
    dz /= len;
    // Kamera yönü (dx, dz); sağ vektör (dz, -dx).
    // Şutçu topun 1,45 m gerisinde ve 0,62 m solunda durur (Kicker._at): kamera onu soluna alır.
    final pos = Vec3(ball.x - dx * 4.6 - dz * 0.42, 1.45, ball.z - dz * 4.6 + dx * 0.42);
    return Camera._(w, h, pos, dx, dz, h * 1.0, h * 0.44);
  }

  factory Camera.forSetup(FreeKickSetup s, double w, double h) {
    final ball = s.ballStart;
    final goal = Vec3(s.goalX, 0, s.distance);
    // Yatay düzlemde kaleden topa doğru birim yön.
    var dx = ball.x - goal.x, dz = ball.z - goal.z;
    final len = math.sqrt(dx * dx + dz * dz);
    dx /= len;
    dz /= len;
    final pos = Vec3(ball.x + dx * back, height, ball.z + dz * back);
    // Kamera -dx,-dz yönüne bakar.
    final sinYaw = -dx, cosYaw = -dz;

    final distBall = back;
    final distGoal = len + back;
    final tanBall = (height - ball.y) / distBall;
    final tanGoal = (height - 1.0) / distGoal; // kale ağzının ortası (1 m)
    var focal = (ballRow - goalRow) * h / (tanBall - tanGoal);
    // Kale ekranın %85'inden geniş olmasın.
    final maxFocal = 0.85 * w * distGoal / (2 * s.goalHW);
    if (focal > maxFocal) focal = maxFocal;
    final principalY = ballRow * h - focal * tanBall;
    return Camera._(w, h, pos, sinYaw, cosYaw, focal, principalY);
  }

  /// İki kamera arasında yumuşak geçiş (kayan kale şakasında kale kayarken bakış da kayar).
  static Camera lerp(Camera a, Camera b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    // Yön, açı üzerinden değil sin/cos üzerinden harmanlanır (aralar küçük, yeterince düzgün).
    var sy = l(a.sinYaw, b.sinYaw), cy = l(a.cosYaw, b.cosYaw);
    final n = math.sqrt(sy * sy + cy * cy);
    sy /= n;
    cy /= n;
    return Camera._(b.width, b.screenHeight, a.pos.lerp(b.pos, t), sy, cy, l(a.focal, b.focal), l(a.principalY, b.principalY));
  }

  /// Dünya → kamera koordinatı (x sağ, y yukarı, z ileri).
  Vec3 _toCamera(Vec3 p) {
    final d = p - pos;
    return Vec3(
      d.x * cosYaw - d.z * sinYaw,
      d.y,
      d.x * sinYaw + d.z * cosYaw,
    );
  }

  /// Dünya noktasının kamera koordinatı (z = kameranın önündeki uzaklık).
  Vec3 toCamera(Vec3 p) => _toCamera(p);

  /// Kamera koordinatındaki bir noktayı ekrana izdüşürür (z > 0 olmalı).
  Offset projectCamera(Vec3 c) =>
      Offset(width / 2 + focal * c.x / c.z, principalY - focal * c.y / c.z);

  Offset project(Vec3 p) {
    final c = _toCamera(p);
    final z = c.z < 0.3 ? 0.3 : c.z;
    return Offset(width / 2 + focal * c.x / z, principalY - focal * c.y / z);
  }

  /// [p] noktasında 1 metrenin kaç piksel olduğu.
  double pixelsPerMeter(Vec3 p) {
    final z = _toCamera(p).z;
    return focal / (z < 0.3 ? 0.3 : z);
  }

  /// Ekrandaki bir noktadan çıkan ışının z = [z] düzlemini kestiği dünya noktası.
  Vec3 unprojectOnPlaneZ(Offset s, double z) {
    // Kamera uzayında ışın yönü.
    final rx = (s.dx - width / 2) / focal;
    final ry = -(s.dy - principalY) / focal;
    const rz = 1.0;
    // Dünyaya geri döndür (yaw'ın tersi).
    final wx = rx * cosYaw + rz * sinYaw;
    final wz = -rx * sinYaw + rz * cosYaw;
    final wy = ry;
    final t = wz.abs() < 1e-6 ? 0.0 : (z - pos.z) / wz;
    return Vec3(pos.x + wx * t, pos.y + wy * t, z);
  }
}
