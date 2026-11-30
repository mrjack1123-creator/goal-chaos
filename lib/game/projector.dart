import 'dart:ui';

import '../physics/camera.dart';
import '../physics/vec3.dart';

/// 3B şekilleri ekrana çizer. Kameranın arkasında kalan kısımları keser,
/// böylece yandaki uzak noktalar ekranda bozuk görünmez.
class Projector {
  static const double near = 0.5;

  final Camera cam;
  const Projector(this.cam);

  Offset project(Vec3 p) => cam.project(p);
  double ppm(Vec3 p) => cam.pixelsPerMeter(p);

  /// Dünya koordinatındaki çokgeni (kesip) ekran yoluna çevirir.
  Path? polygon(List<Vec3> pts) {
    var poly = [for (final p in pts) cam.toCamera(p)];
    final out = <Vec3>[];
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      final ina = a.z >= near, inb = b.z >= near;
      if (ina) out.add(a);
      if (ina != inb) {
        final t = (near - a.z) / (b.z - a.z);
        out.add(a.lerp(b, t));
      }
    }
    if (out.length < 3) return null;
    poly = out;
    final path = Path()..moveTo(cam.projectCamera(poly[0]).dx, cam.projectCamera(poly[0]).dy);
    for (var i = 1; i < poly.length; i++) {
      final s = cam.projectCamera(poly[i]);
      path.lineTo(s.dx, s.dy);
    }
    return path..close();
  }

  void fillPolygon(Canvas c, List<Vec3> pts, Paint p) {
    final path = polygon(pts);
    if (path != null) c.drawPath(path, p);
  }

  /// Yerde (y = 0) [a]'dan [b]'ye, [width] metre genişliğinde boyalı çizgi.
  void groundLine(Canvas c, Vec3 a, Vec3 b, double width, Paint p) {
    final dx = b.x - a.x, dz = b.z - a.z;
    final len = (Vec3(dx, 0, dz)).length;
    if (len < 1e-6) return;
    final nx = -dz / len * width / 2, nz = dx / len * width / 2;
    fillPolygon(c, [
      Vec3(a.x + nx, 0.005, a.z + nz),
      Vec3(b.x + nx, 0.005, b.z + nz),
      Vec3(b.x - nx, 0.005, b.z - nz),
      Vec3(a.x - nx, 0.005, a.z - nz),
    ], p);
  }

  /// Düz bir 3B doğru parçası (kameranın arkası kesilir).
  void line(Canvas c, Vec3 a, Vec3 b, Paint p) {
    var ca = cam.toCamera(a), cb = cam.toCamera(b);
    if (ca.z < near && cb.z < near) return;
    if (ca.z < near) ca = ca.lerp(cb, (near - ca.z) / (cb.z - ca.z));
    if (cb.z < near) cb = cb.lerp(ca, (near - cb.z) / (ca.z - cb.z));
    c.drawLine(cam.projectCamera(ca), cam.projectCamera(cb), p);
  }
}
