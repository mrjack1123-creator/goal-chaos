import 'dart:math' as math;

/// Basit, değişmez 3B vektör.
/// Dünya ekseni: x = sağ (+) / sol (-), y = yukarı, z = kaleye doğru ileri.
class Vec3 {
  final double x, y, z;
  const Vec3(this.x, this.y, this.z);

  static const zero = Vec3(0, 0, 0);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double k) => Vec3(x * k, y * k, z * k);
  Vec3 operator -() => Vec3(-x, -y, -z);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;

  Vec3 cross(Vec3 o) => Vec3(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );

  double get length => math.sqrt(x * x + y * y + z * z);
  double get lengthSquared => x * x + y * y + z * z;

  /// Birim vektör (uzunluk 0 ise sıfır döner).
  Vec3 get normalized {
    final l = length;
    return l < 1e-12 ? Vec3.zero : Vec3(x / l, y / l, z / l);
  }

  double distanceTo(Vec3 o) => (this - o).length;

  Vec3 withY(double ny) => Vec3(x, ny, z);

  Vec3 lerp(Vec3 o, double t) =>
      Vec3(x + (o.x - x) * t, y + (o.y - y) * t, z + (o.z - z) * t);

  @override
  String toString() =>
      'Vec3(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)}, ${z.toStringAsFixed(2)})';
}
