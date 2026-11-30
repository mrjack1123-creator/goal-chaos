import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../physics/ball.dart';
import '../physics/body.dart';
import '../physics/camera.dart';
import '../physics/vec3.dart';
import '../render3d/renderer.dart';
import 'kits.dart';

/// Bir oyuncunun görünüşü: forma, ten, saç.
class Look {
  final Kit kit;
  final Color skin;
  final Color hair;
  final bool keeper;
  const Look(this.kit, this.skin, this.hair, {this.keeper = false});

  static const skins = [
    Color(0xFFF1C9A0), Color(0xFFC68642), Color(0xFFE0AC69),
    Color(0xFF8D5524), Color(0xFFFFDBAC), Color(0xFF5C3A21),
  ];
  static const hairs = [
    Color(0xFF231710), Color(0xFF111111), Color(0xFF6B4423), Color(0xFFD9B26F), Color(0xFF9A3B1E),
  ];

  factory Look.forWall(Kit kit, int i) =>
      Look(kit, skins[(i * 5 + 2) % skins.length], hairs[(i * 3 + 1) % hairs.length]);

  static const keeperLook = Look(Kit.keeper, Color(0xFFE0AC69), Color(0xFF231710), keeper: true);
}

/// İnsanı kemiklerinden çizer: her kemiğe kendi rengi.
void drawHuman(Renderer3D r, List<Bone> bones, Look look) {
  final kit = look.kit;
  for (final b in bones) {
    switch (b.part) {
      case Part.head:
        r.sphere(b.a, b.r, (n, p) => _headColor(n, look));
      case Part.hand:
        r.sphere(b.a, b.r, solid(look.keeper ? const Color(0xFFFF7A1A) : look.skin), gloss: 0.2);
      case Part.foot:
        r.capsule(b.a, b.b, b.r, solid(const Color(0xFF15161A)), gloss: 0.6);
      case Part.thigh:
        // Şort uyluğun üst kısmında biter, altta diz (ten) görünür.
        final ab = b.b - b.a;
        final l2 = ab.lengthSquared;
        r.capsule(b.a, b.b, b.r, (n, p) {
          if (l2 < 1e-6) return kit.shorts;
          final t = (p - b.a).dot(ab) / l2;
          return t < 0.62 ? kit.shorts : look.skin;
        }, gloss: 0.18);
      default:
        final c = switch (b.part) {
          Part.torso || Part.upperArm => kit.shirt,
          Part.forearm => look.keeper ? kit.shirt : look.skin,
          Part.thigh => kit.shorts,
          Part.shin => kit.socks,
          Part.neck => look.skin,
          _ => kit.shirt,
        };
        // Forma kumaşı az parlar, ten biraz daha.
        r.capsule(b.a, b.b, b.r, solid(c), gloss: b.part == Part.neck ? 0.25 : 0.18);
    }
  }
}

Color _headColor(Vec3 n, Look look) {
  // Saç: başın üstü ve arkası. Yüz kameraya (−z) bakar.
  if (n.y > 0.42 || (n.z > 0.35 && n.y > -0.1)) return look.hair;
  // Gözler: yüzde iki küçük koyu nokta.
  if (n.z < -0.8 && n.y > 0.02 && n.y < 0.22 && n.x.abs() > 0.18 && n.x.abs() < 0.38) {
    return const Color(0xFF1A1410);
  }
  return look.skin;
}

/// Boss zürafa: benekli post, takım forması gövdede, koyu boynuzcuklar.
void drawGiraffe(Renderer3D r, List<Bone> bones, Kit kit) {
  const hide = Color(0xFFF2B33D), spot = Color(0xFF8E4F18);
  Color spotted(Vec3 n, Vec3 p) {
    final v = math.sin(p.x * 11 + p.y * 3) * math.sin(p.y * 9 - p.z * 6) +
        0.4 * math.sin(p.z * 13 + p.x * 4);
    return v > 0.3 ? spot : hide;
  }

  for (final b in bones) {
    switch (b.part) {
      case Part.torso:
        // Gövdede takım formasından bir kuşak, gerisi benekli post.
        final mid = b.a.lerp(b.b, 0.5);
        r.capsule(b.a, b.b, b.r, (n, p) => (p.x - mid.x).abs() < 0.2 ? kit.shirt : spotted(n, p),
            gloss: 0.15);
      case Part.horn:
        r.capsule(b.a, b.b, b.r, solid(const Color(0xFF3A2414)));
      case Part.head:
        r.capsule(b.a, b.b, b.r, (n, p) {
          // Troll yüz: büyük gözler, burnun ucu koyu.
          if (n.z < -0.75 && n.y > 0.15 && n.x.abs() > 0.15 && n.x.abs() < 0.5) {
            return n.y > 0.3 ? const Color(0xFFFFFFFF) : const Color(0xFF111111);
          }
          if (n.z < -0.6 && n.y < -0.35) return const Color(0xFFE8557A); // dil
          return spotted(n, p);
        }, gloss: 0.2);
      default:
        r.capsule(b.a, b.b, b.r, spotted, gloss: 0.15);
    }
  }
}

/// Top: bizim desenimiz (turuncu ve lacivert yuvarlak paneller, ince dikiş).
void drawBall(Renderer3D r, Vec3 pos, double spinAngle, double rollAngle, {bool fire = false}) {
  final cs = math.cos(spinAngle), ss = math.sin(spinAngle);
  final cr = math.cos(rollAngle), sr = math.sin(rollAngle);
  // Dünya normalini topun yerel eksenine çevir (önce yuvarlanma, sonra falso dönüşü).
  Vec3 local(Vec3 n) {
    final x1 = n.x * cs - n.z * ss, z1 = n.x * ss + n.z * cs;
    final y2 = n.y * cr - z1 * sr, z2 = n.y * sr + z1 * cr;
    return Vec3(x1, y2, z2);
  }

  const dirs = [
    Vec3(1, 0, 0), Vec3(-1, 0, 0), Vec3(0, 1, 0), Vec3(0, -1, 0), Vec3(0, 0, 1), Vec3(0, 0, -1),
  ];
  r.sphere(pos, BallPhysics.radius, (n, _) {
    final l = local(n);
    for (var i = 0; i < dirs.length; i++) {
      final d = l.dot(dirs[i]);
      if (d > 0.86) return i.isEven ? const Color(0xFFFF6A00) : const Color(0xFF1E3A8A);
      if (d > 0.82) return const Color(0xFF2A2A2A);
    }
    return fire ? const Color(0xFFFFE6B0) : const Color(0xFFF7F7F7);
  }, gloss: 0.8, segments: 18);
}

/// Direkler ve üst direk: parlak beyaz boru.
void drawPosts(Renderer3D r, List<Bone> posts) {
  for (final p in posts) {
    r.capsule(p.a, p.b, p.r, solid(const Color(0xFFF4F6F8)), gloss: 0.9);
  }
}

// ---------- Çim ----------

/// Çim dokusu: binlerce küçük, farklı tonlarda çim yaprağı (bir kez üretilir).
Future<Image> makeGrassTexture() async {
  const size = 256;
  final rec = PictureRecorder();
  final c = Canvas(rec);
  final rng = math.Random(3);
  c.drawRect(const Rect.fromLTWH(0, 0, size + 0.0, size + 0.0), Paint()..color = const Color(0xFFC9D9B4));
  final p = Paint()..strokeCap = StrokeCap.round;
  for (var i = 0; i < 9000; i++) {
    final x = rng.nextDouble() * size, y = rng.nextDouble() * size;
    final v = 0.8 + rng.nextDouble() * 0.2;
    p
      ..color = Color.fromARGB(255, (150 * v).round(), (205 * v).round(), (130 * v).round())
      ..strokeWidth = 0.8 + rng.nextDouble() * 1.2;
    final a = (rng.nextDouble() - 0.5) * 1.2 - math.pi / 2;
    final l = 2 + rng.nextDouble() * 4;
    final o = Offset(x, y);
    // Kenardan taşanı karşı tarafa da çiz: döşeme dikişsiz olsun.
    for (final dx in const [-size, 0, size]) {
      for (final dy in const [-size, 0, size]) {
        final s = o.translate(dx + 0.0, dy + 0.0);
        if (s.dx < -8 || s.dx > size + 8 || s.dy < -8 || s.dy > size + 8) continue;
        c.drawLine(s, s + Offset(math.cos(a), math.sin(a)) * l, p);
      }
    }
  }
  return rec.endRecording().toImage(size, size);
}

/// Dokulu, şeritli çim zemini (perspektifle döşenmiş ızgara).
void paintGrass(Canvas c, Camera cam, Image? texture, double zNear, double zFar,
    double stripeFrom, double stripeTo) {
  const halfX = 34.0;
  const texPerMeter = 96.0; // 1 m = 96 doku pikseli (≈2.7 kez tekrar)
  final pos = <double>[], uv = <double>[], col = <int>[];

  int tint(double x, double z) {
    // Biçme şeritleri: 4 m'de bir açık/koyu; uzak çim hafif puslu.
    final band = ((z - stripeFrom) / 4).floor();
    final light = band.isEven && z > stripeFrom && z < stripeTo;
    final base = light ? const Color(0xFF52B848) : const Color(0xFF3E9A39);
    final camDist = (Vec3(x, 0, z) - cam.pos).length;
    final haze = ((camDist - 15) / 60).clamp(0.0, 0.35);
    final cc = Color.lerp(base, const Color(0xFF7FA87A), haze)!;
    return cc.toARGB32();
  }

  // Yakında sık, uzakta seyrek satırlar.
  final zs = <double>[];
  for (var z = zNear; z < zFar; z += z < 8 ? 0.6 : (z < 20 ? 1.0 : 2.0)) {
    zs.add(z);
  }
  zs.add(zFar);
  // Şerit sınırları tam çizgi olsun diye ızgaraya ekle.
  for (var z = stripeFrom; z < stripeTo; z += 4) {
    if (z > zNear && z < zFar) zs.add(z);
  }
  zs.sort();
  const dx = 2.0;
  for (var i = 0; i < zs.length - 1; i++) {
    final z0 = zs[i], z1 = zs[i + 1];
    if (z1 - z0 < 1e-3) continue;
    final zc = (z0 + z1) / 2;
    for (var x0 = -halfX; x0 < halfX; x0 += dx) {
      final x1 = x0 + dx;
      final corners = [Vec3(x0, 0, z0), Vec3(x1, 0, z0), Vec3(x1, 0, z1), Vec3(x0, 0, z1)];
      final cams = [for (final p in corners) cam.toCamera(p)];
      if (cams.any((p) => p.z < 0.35)) continue;
      final s = [for (final p in cams) cam.projectCamera(p)];
      final t = tint((x0 + x1) / 2, zc);
      for (final k in const [0, 1, 2, 0, 2, 3]) {
        pos
          ..add(s[k].dx)
          ..add(s[k].dy);
        uv
          ..add(corners[k].x * texPerMeter)
          ..add(corners[k].z * texPerMeter);
        col.add(t);
      }
    }
  }
  final v = Vertices.raw(
    VertexMode.triangles,
    Float32List.fromList(pos),
    textureCoordinates: Float32List.fromList(uv),
    colors: Int32List.fromList(col),
  );
  final paint = Paint();
  if (texture != null) {
    paint.shader = ImageShader(texture, TileMode.repeated, TileMode.repeated, Float64List.fromList([
      1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, //
    ]), filterQuality: FilterQuality.medium);
    c.drawVertices(v, BlendMode.modulate, paint);
  } else {
    c.drawVertices(v, BlendMode.dst, paint);
  }
  v.dispose();
}
