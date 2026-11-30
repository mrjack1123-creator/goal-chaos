import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart' show HSVColor;

import '../physics/ball.dart';
import '../physics/body.dart';
import '../physics/camera.dart';
import '../physics/vec3.dart';
import '../render3d/renderer.dart';
import 'kits.dart';

/// Bir oyuncunun görünüşü: forma, ten, saç, saç modeli, krampon.
class Look {
  final Kit kit;
  final Color skin;
  final Color hair;
  final HairStyle hairStyle;
  final Color boots;
  final bool keeper;
  const Look(this.kit, this.skin, this.hair,
      {this.hairStyle = HairStyle.short, this.boots = const Color(0xFF15161A), this.keeper = false});

  static const skins = [
    Color(0xFFF1C9A0), Color(0xFFC68642), Color(0xFFE0AC69),
    Color(0xFF8D5524), Color(0xFFFFDBAC), Color(0xFF5C3A21),
  ];
  static const hairs = [
    Color(0xFF231710), Color(0xFF111111), Color(0xFF6B4423), Color(0xFFD9B26F), Color(0xFF9A3B1E),
  ];

  /// Krampon renkleri: siyah, beyaz, neon turuncu, elektrik mavisi, neon yeşil.
  static const bootColors = [
    Color(0xFF15161A), Color(0xFFF2F2F2), Color(0xFFFF6A1A), Color(0xFF2F6BFF), Color(0xFF9CFF3A),
  ];

  factory Look.forWall(Kit kit, int i) => Look(
        kit,
        skins[(i * 5 + 2) % skins.length],
        hairs[(i * 3 + 1) % hairs.length],
        hairStyle: const [HairStyle.short, HairStyle.curly, HairStyle.long, HairStyle.short, HairStyle.buzz, HairStyle.bald][(i * 2 + 1) % 6],
        boots: bootColors[(i * 3 + 2) % bootColors.length],
      );

  static const kickerLook = Look(Kit.home, Color(0xFFC68642), Color(0xFF111111),
      hairStyle: HairStyle.curly, boots: Color(0xFF9CFF3A));

  static const keeperLook = Look(Kit.keeper, Color(0xFFE0AC69), Color(0xFF231710),
      hairStyle: HairStyle.short, boots: Color(0xFF15161A), keeper: true);
}

enum HairStyle { short, buzz, long, bald, curly }

/// İnsanı kemiklerinden çizer: her kemik kendi renginde, forma ayrıntılarıyla.
void drawHuman(Renderer3D r, List<Bone> bones, Look look) {
  final kit = look.kit, trim = kit.trim;
  var mainTorso = true;
  r.beginGroup();
  for (final b in bones) {
    // Yüz ve saç ayrıntıları.
    switch (b.part) {
      case Part.hair:
        if (look.hairStyle == HairStyle.bald || look.hairStyle == HairStyle.buzz) continue;
        r.capsule(b.a, b.b, b.r * (look.hairStyle == HairStyle.curly ? 1.1 : 1), null,
            color: look.hair, gloss: 0.35);
        continue;
      case Part.eye:
        r.capsule(b.a, b.b, b.r, null, color: const Color(0xFFFFFFFF), gloss: 0.6, ink: false);
        continue;
      case Part.pupil:
        r.capsule(b.a, b.b, b.r, null, color: const Color(0xFF1A1220), gloss: 1, ink: false);
        continue;
      case Part.brow:
        r.capsule(b.a, b.b, b.r, null, color: shade(look.hair, -0.25), ink: false);
        continue;
      default:
    }
    final ab = b.b - b.a;
    final l2 = ab.lengthSquared;
    double along(Vec3 p) => l2 < 1e-9 ? 0 : ((p - b.a).dot(ab) / l2).clamp(0.0, 1.0);
    var gloss = 0.16;
    Albedo? albedo;
    Color? color;
    var cuts = const <double>[];
    switch (b.part) {
      case Part.head:
        final up = l2 < 1e-9 ? const Vec3(0, 1, 0) : ab.normalized;
        albedo = (n, p) => _headColor(n, up, look);
        gloss = 0.28;
      case Part.hand:
        // Kaleci eldiveni: avuç (topa bakan yüz) beyaz, sırtı turuncu.
        if (look.keeper) {
          albedo = (n, p) => n.z < -0.25 ? const Color(0xFFF4F4F4) : const Color(0xFFFF7A1A);
        } else {
          color = look.skin;
        }
        gloss = 0.25;
      case Part.foot:
        albedo = (n, p) => n.y < -0.35 ? const Color(0xFFDDDDDD) : look.boots;
        gloss = 0.75;
      case Part.torso:
        if (mainTorso) {
          mainTorso = false;
          final side = shade(kit.shirt, -0.12);
          albedo = (n, p) {
            // V yaka (önde, üstte) ve yanlarda koyu panel.
            if (along(p) > 0.95 && n.z < -0.35 && n.x.abs() < 0.22 && n.y > 0.1) return trim;
            if (n.x.abs() > 0.86) return side;
            return kit.shirt;
          };
        } else {
          color = kit.shirt;
        }
      case Part.upperArm:
        if (look.keeper) {
          color = kit.shirt;
        } else {
          albedo = (n, p) => along(p) > 0.82 ? trim : kit.shirt;
          cuts = const [0.82];
        }
      case Part.forearm:
        if (look.keeper) {
          albedo = (n, p) => along(p) > 0.86 ? const Color(0xFFF4F4F4) : kit.shirt;
          cuts = const [0.86];
        } else {
          color = look.skin;
          gloss = 0.24;
        }
      case Part.thigh:
        // Leğen kemiği (şort) ile uyluklar: şort uyluğun üst yarısında biter.
        final isLeg = ab.y.abs() > 0.1 || ab.length > 0.25;
        if (isLeg) {
          albedo = (n, p) {
            final t = along(p);
            if (t < 0.5) return kit.shorts;
            if (t < 0.55) return trim;
            return look.skin;
          };
          cuts = const [0.5, 0.55];
        } else {
          color = kit.shorts;
        }
      case Part.shin:
        albedo = (n, p) {
          final t = along(p);
          if (t < 0.1) return trim; // çorap bandı
          if (t > 0.9) return look.boots; // bilek: krampon yakası
          return kit.socks;
        };
        cuts = const [0.1, 0.9];
      case Part.neck:
        color = look.skin;
        gloss = 0.24;
      default:
        color = kit.shirt;
    }
    r.capsule(b.a, b.b, b.r, albedo,
        color: color, rb: b.rb, flat: b.flat, gloss: gloss, cuts: cuts, ink: !b.cosmetic);
  }
  r.endGroup();
}

/// Baş: yüz kameraya (−z) bakar. Normal başın kendi eksenine çevrilir,
/// böylece kaleci yana uçarken de saç başın üstünde kalır.
Color _headColor(Vec3 n, Vec3 up, Look look) {
  final side = Vec3(up.y, -up.x, 0);
  final ny = n.dot(up), nx = n.dot(side), nz = n.z;
  final ax = nx.abs();
  // Yüz ayrıntıları (önde).
  if (nz < -0.7) {
    if (ny < -0.3 && ny > -0.38 && ax < 0.2) return shade(look.skin, -0.32); // ağız
  }
  final bool hair = switch (look.hairStyle) {
    HairStyle.bald => false,
    HairStyle.short || HairStyle.buzz =>
      ny > 0.42 - 0.12 * ax || (nz > 0.2 && ny > -0.25) || (ax > 0.82 && ny > 0.15 && nz > -0.4),
    HairStyle.long => ny > 0.36 || (nz > -0.05 && ny > -0.8) || (ax > 0.7 && ny > -0.55 && nz > -0.5),
    HairStyle.curly => ny > 0.3 - 0.1 * ax || (nz > 0.1 && ny > -0.3) || (ax > 0.75 && ny > 0.05),
  };
  if (!hair) return look.skin;
  if (look.hairStyle == HairStyle.buzz) return Color.lerp(look.hair, look.skin, 0.45)!;
  return look.hair;
}

/// Zürafa postu dokusu: krem çizgilerle ayrılmış kahverengi lekeler.
/// Dikişsiz döşenir (kenarlar birbirine uyar); açılışta bir kez üretilir.
Future<Image> makeGiraffeTexture() {
  const size = 256, cells = 7;
  final rng = math.Random(9);
  // Leke merkezleri (döşenebilir ızgara).
  final fx = List.generate(cells * cells, (_) => rng.nextDouble());
  final fy = List.generate(cells * cells, (_) => rng.nextDouble());
  final tone = List.generate(cells * cells, (_) => rng.nextDouble());
  final px = Uint8List(size * size * 4);
  const cell = size / cells;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final gx = (x / cell).floor(), gy = (y / cell).floor();
      var d1 = 1e9, d2 = 1e9, best = 0;
      for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
          final cx = gx + i, cy = gy + j;
          final id = ((cy % cells + cells) % cells) * cells + ((cx % cells + cells) % cells);
          final ox = (cx + 0.15 + fx[id] * 0.7) * cell, oy = (cy + 0.15 + fy[id] * 0.7) * cell;
          final d = (x - ox) * (x - ox) + (y - oy) * (y - oy);
          if (d < d1) {
            d2 = d1;
            d1 = d;
            best = id;
          } else if (d < d2) {
            d2 = d;
          }
        }
      }
      final edge = math.sqrt(d2) - math.sqrt(d1);
      int r, g, b;
      if (edge < 4.5) {
        // Krem çizgi (kenarı yumuşak).
        final k = (edge / 4.5).clamp(0.0, 1.0);
        r = (246 - 20 * k).round();
        g = (223 - 30 * k).round();
        b = (164 - 40 * k).round();
      } else {
        final t = tone[best];
        r = (200 - 50 * t).round();
        g = (112 - 30 * t).round();
        b = (38 - 10 * t).round();
      }
      final o = (y * size + x) * 4;
      px[o] = r;
      px[o + 1] = g;
      px[o + 2] = b;
      px[o + 3] = 255;
    }
  }
  final done = Completer<Image>();
  decodeImageFromPixels(px, size, size, PixelFormat.rgba8888, done.complete);
  return done.future;
}

/// Boss troll zürafa: dokulu post, takım renginde kuşak, kocaman çizgi film gözleri.
void drawGiraffe(Renderer3D r, List<Bone> bones, Kit kit, {Image? hide}) {
  const cream = Color(0xFFF6DFA4), patch = Color(0xFFC9762A);
  // 1 m = 420 doku pikseli: bir doku karesi ~0,6 m (lekeler ~9 cm).
  const tpm = 420.0;
  r.beginGroup();
  for (final b in bones) {
    switch (b.part) {
      case Part.band:
        r.capsule(b.a, b.b, b.r, null,
            color: kit.shirt, rb: b.rb, flat: b.flat, gloss: 0.2, ink: false, zBias: 0.5, caps: false);
      case Part.snout:
        r.capsule(b.a, b.b, b.r, null, color: const Color(0xFFD9A066), rb: b.rb, gloss: 0.25);
      case Part.eye:
        r.capsule(b.a, b.b, b.r, null, color: const Color(0xFFFFFFFF), gloss: 0.6);
      case Part.pupil:
        r.capsule(b.a, b.b, b.r, null, color: const Color(0xFF14101A), gloss: 1, ink: false);
      case Part.brow || Part.mane || Part.hoof:
        r.capsule(b.a, b.b, b.r, null, color: const Color(0xFF4A2A14), rb: b.rb, gloss: 0.2);
      case Part.tongue:
        r.capsule(b.a, b.b, b.r, null, color: const Color(0xFFF06292), rb: b.rb, gloss: 0.5);
      default:
        final long = (b.b - b.a).length > 0.12 || b.part == Part.torso;
        if (hide != null && long) {
          r.capsule(b.a, b.b, b.r, null,
              rb: b.rb, flat: b.flat, gloss: 0.15, texture: hide, texPerMeter: tpm);
        } else {
          r.capsule(b.a, b.b, b.r, null,
              color: long ? patch : cream, rb: b.rb, flat: b.flat, gloss: 0.15, ink: !b.cosmetic);
        }
    }
  }
  r.endGroup();
}

/// Bir top tasarımı. Hepsi bizim; hiçbiri gerçek bir markanın topuna benzemez.
class BallDesign {
  final String name;

  /// Topun yerel yüzey yönüne göre rengi.
  final Color Function(Vec3 local) paint;
  final double gloss;

  /// Kaç golde açılır.
  final int unlockGoals;
  const BallDesign(this.name, this.paint, {this.gloss = 0.7, this.unlockGoals = 0});

  static final List<BallDesign> all = [
    BallDesign('Klasik', _classic, unlockGoals: 0),
    BallDesign('Zebra', _zebra, unlockGoals: 2),
    BallDesign('Ateş', _fire, unlockGoals: 5),
    BallDesign('Yıldız', _star, gloss: 0.9, unlockGoals: 9),
    BallDesign('Gökkuşağı', _rainbow, unlockGoals: 14),
    BallDesign('Galaksi', _galaxy, gloss: 1, unlockGoals: 20),
  ];
}

const _ballDirs = [
  Vec3(1, 0, 0), Vec3(-1, 0, 0), Vec3(0, 1, 0), Vec3(0, -1, 0), Vec3(0, 0, 1), Vec3(0, 0, -1),
];

// Klasik: turuncu ve lacivert yuvarlak paneller, ince koyu dikiş.
Color _classic(Vec3 l) {
  for (var i = 0; i < _ballDirs.length; i++) {
    final d = l.dot(_ballDirs[i]);
    if (d > 0.86) return i.isEven ? const Color(0xFFFF6A00) : const Color(0xFF1E3A8A);
    if (d > 0.82) return const Color(0xFF2A2A2A);
  }
  return const Color(0xFFF7F7F7);
}

// Zebra: eğik siyah-beyaz şeritler.
Color _zebra(Vec3 l) =>
    math.sin((l.y + l.x * 0.5) * 9) > 0.15 ? const Color(0xFF111111) : const Color(0xFFF7F7F7);

// Ateş: kırmızıdan sarıya dönen sarmal alevler.
Color _fire(Vec3 l) {
  final a = math.atan2(l.z, l.x) + l.y * 4;
  final v = (math.sin(a * 3) + 1) / 2;
  return Color.lerp(const Color(0xFFD7191C), const Color(0xFFFFD23F), v)!;
}

// Yıldız: lacivert zeminde altın beş köşeli yıldızlar (altı yönde).
Color _star(Vec3 l) {
  for (final d in _ballDirs) {
    final c = l.dot(d);
    if (c < 0.7) continue;
    // Yönün çevresinde açı → yıldız biçimi.
    final ref = d.y.abs() > 0.9 ? const Vec3(1, 0, 0) : const Vec3(0, 1, 0);
    final u = d.cross(ref).normalized, w = d.cross(u);
    final ang = math.atan2(l.dot(w), l.dot(u));
    final rad = math.sqrt(math.max(0, 1 - c * c));
    final limit = 0.42 + 0.22 * math.cos(ang * 5);
    if (rad < limit * 0.75) return const Color(0xFFFFC83D);
  }
  return const Color(0xFF1B2A6B);
}

// Gökkuşağı: çevresi boyunca renk tonu değişir.
Color _rainbow(Vec3 l) {
  final h = (math.atan2(l.z, l.x) / (2 * math.pi) + 0.5) * 360;
  return HSVColor.fromAHSV(1, h, 0.75, 1).toColor();
}

// Galaksi: koyu mor zemin, rastgele parlayan yıldız noktaları.
Color _galaxy(Vec3 l) {
  final h = ((l.x * 7).floor() * 73856093) ^ ((l.y * 7).floor() * 19349663) ^ ((l.z * 7).floor() * 83492791);
  if (h % 5 == 0 && (l.x * 7 - (l.x * 7).floor() - 0.5).abs() < 0.3) return const Color(0xFFFFFFFF);
  final v = (math.sin(l.x * 5 + l.y * 3) + 1) / 2;
  return Color.lerp(const Color(0xFF1A0B3D), const Color(0xFF5B21B6), v)!;
}

/// Top: seçili tasarımla, dönüşüyle birlikte çizilir.
void drawBall(Renderer3D r, Vec3 pos, double spinAngle, double rollAngle,
    {bool fire = false, BallDesign? design}) {
  final d = design ?? BallDesign.all.first;
  final cs = math.cos(spinAngle), ss = math.sin(spinAngle);
  final cr = math.cos(rollAngle), sr = math.sin(rollAngle);
  // Dünya normalini topun yerel eksenine çevir (önce yuvarlanma, sonra falso dönüşü).
  Vec3 local(Vec3 n) {
    final x1 = n.x * cs - n.z * ss, z1 = n.x * ss + n.z * cs;
    final y2 = n.y * cr - z1 * sr, z2 = n.y * sr + z1 * cr;
    return Vec3(x1, y2, z2);
  }

  r.sphere(pos, BallPhysics.radius, (n, _) {
    final c = d.paint(local(n));
    return fire ? Color.lerp(c, const Color(0xFFFFB347), 0.35)! : c;
  }, gloss: d.gloss, segments: 20);
}

/// Direkler ve üst direk: parlak beyaz boru.
void drawPosts(Renderer3D r, List<Bone> posts) {
  for (final p in posts) {
    r.capsule(p.a, p.b, p.r, null, color: const Color(0xFFF4F6F8), gloss: 0.9);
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
