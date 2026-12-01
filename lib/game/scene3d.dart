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
import 'body_mesh.dart';
import 'kits.dart';

/// Bir oyuncunun kimliği ve görünüşü: forma, ten, saç ve saç modeli, sakal/bıyık,
/// vücut yapısı, göz ve kaş, baş biçimi, krampon. Her oyuncu ayrı bir kişidir.
class Look {
  final Kit kit;
  final Color skin;
  final Color hair;
  final HairStyle hairStyle;
  final FacialHair facialHair;
  final Build build;
  final Color boots;
  final bool keeper;

  /// Göz büyüklüğü, kaş kalınlığı, baş büyüklüğü (1 = ortalama).
  final double eyeScale, browScale, headScale;

  const Look(this.kit, this.skin, this.hair,
      {this.hairStyle = HairStyle.short,
      this.facialHair = FacialHair.none,
      this.build = Build.athletic,
      this.boots = const Color(0xFF15161A),
      this.keeper = false,
      this.eyeScale = 1,
      this.browScale = 1,
      this.headScale = 1});

  static const skins = [
    Color(0xFFF1C9A0), Color(0xFFC68642), Color(0xFFE0AC69), Color(0xFF8D5524),
    Color(0xFFFFDBAC), Color(0xFF5C3A21), Color(0xFFD6A27A), Color(0xFFA0663C),
  ];
  static const hairs = [
    Color(0xFF231710), Color(0xFF111111), Color(0xFF6B4423), Color(0xFFD9B26F),
    Color(0xFF9A3B1E), Color(0xFF3B2A1E), Color(0xFF8A8A8A),
  ];

  /// Krampon renkleri: siyah, beyaz, neon turuncu, elektrik mavisi, neon yeşil, kırmızı.
  static const bootColors = [
    Color(0xFF15161A), Color(0xFFF2F2F2), Color(0xFFFF6A1A), Color(0xFF2F6BFF),
    Color(0xFF9CFF3A), Color(0xFFE53935),
  ];

  /// [seed]'den tutarlı bir kişi üretir: aynı tohum her zaman aynı kişiyi verir
  /// (aynı takımın oyuncuları her maçta aynı yüzlerle çıkar).
  factory Look.person(int seed, Kit kit, {bool keeper = false}) {
    final r = math.Random(seed * 7919 + 17);
    T pick<T>(List<T> l) => l[r.nextInt(l.length)];
    final skin = pick(skins);
    var style = pick(const [
      HairStyle.short, HairStyle.short, HairStyle.buzz, HairStyle.curly, HairStyle.long,
      HairStyle.bald, HairStyle.mohawk, HairStyle.afro,
    ]);
    var hair = pick(hairs);
    // Gri saç yalnızca arada bir; afro koyu saçla.
    if (hair == const Color(0xFF8A8A8A) && r.nextDouble() < 0.6) hair = hairs[0];
    if (style == HairStyle.afro) hair = r.nextBool() ? hairs[1] : hairs[0];
    if (keeper && style == HairStyle.afro) style = HairStyle.short;
    return Look(
      kit,
      skin,
      hair,
      hairStyle: style,
      facialHair: pick(const [
        FacialHair.none, FacialHair.none, FacialHair.stubble, FacialHair.beard,
        FacialHair.mustache, FacialHair.goatee,
      ]),
      build: pick(const [Build.athletic, Build.athletic, Build.slim, Build.stocky]),
      boots: pick(bootColors),
      keeper: keeper,
      eyeScale: 0.85 + r.nextDouble() * 0.3,
      browScale: 0.8 + r.nextDouble() * 0.7,
      headScale: 0.95 + r.nextDouble() * 0.1,
    );
  }

  /// Bizim oyuncumuz (şutçu): sabit kimlik. Kısa saç, hafif sakal, atletik.
  static const kickerLook = Look(Kit.home, Color(0xFFC68642), Color(0xFF111111),
      hairStyle: HairStyle.short, facialHair: FacialHair.stubble, boots: Color(0xFF9CFF3A),
      browScale: 1.2);
}

enum HairStyle { short, buzz, long, bald, curly, mohawk, afro }

enum FacialHair { none, stubble, beard, mustache, goatee }

/// İnsanı çizer. Vücut tek parça, dikişsiz bir ağdır (bkz. [BodyMesh]): gövde,
/// omuzlar, boyun, kollar, eller ve bacaklar yumuşakça kaynaşmış tek yüzey; iskelete
/// bağlı deri her karede kemiklerle bükülür. Baş, saç ve yüz ayrıntıları ayrı
/// parçalardır. **Hepsi karakterin kendi yönüne bağlıdır** (dünya eksenlerine değil):
/// karakter hangi yöne dönerse yüzü, saçı ve elleri de onunla döner.
void drawHuman(Renderer3D r, List<Bone> bones, Look look) {
  final skin = look.skin;
  r.beginGroup();

  // Karakterin kendi eksenleri: yukarı (gövde), yan (kalça), ön (yüzün baktığı yön).
  final up = (bones[0].b - bones[0].a).normalized;
  final side = (bones[16].b - bones[16].a).normalized;
  final face = faceOf(bones);

  // Yakındaki karakter (şutçu) sık ağla, uzaktakiler seyrek ağla.
  final pelvis = bones[16].a.lerp(bones[16].b, 0.5);
  // Ekrandaki boyuta göre ayrıntı: yakın (şutçu) sık, orta seyrek, uzak (baraj, kaleci) en seyrek.
  final ppm = r.cam.pixelsPerMeter(pelvis);
  final lod = ppm > 140 ? 0 : (ppm > 100 ? 1 : 2);
  final bm = BodyMesh.of(lod, lod == 0 ? Build.athletic : look.build);
  bm.skin(bones);
  r.mesh(bm.outPos, bm.outNrm, _noColors(bm), bm.mesh.tris,
      gloss: 0.16, palette: _palette(look), uv: _uvFor(bm));

  // Kaleci eldivenleri: ön kol yönünde büyük, avucu beyaz (karakterin yönüne bağlı).
  if (look.keeper) {
    for (final (fa, hd) in const [(4, 5), (7, 8)]) {
      final a2 = (bones[fa].b - bones[fa].a).normalized;
      final hp = bones[hd].a;
      r.capsule(hp - a2 * 0.01, hp + a2 * 0.07, 0.06, (n, p) => n.dot(face) > 0.25 || n.dot(a2) > 0.4
          ? const Color(0xFFF4F4F4)
          : const Color(0xFFFF7A1A),
          rb: 0.055, gloss: 0.25, zBias: 0.1);
    }
  }

  // ---- Baş ve yüz ----
  // Yüz parçaları yalnızca kameraya dönükse çizilir (arkadaki göz kafanın üstünden görünmez).
  // Çizim sırası grubun içinde: gövde → baş → saç → yüz parçaları.
  final headC = bones[2].a;
  final toCam = r.cam.pos - headC;
  for (final b in bones) {
    if (_isFeature(b) && (b.a - headC).dot(toCam) <= 0) continue;
    switch (b.part) {
      case Part.head:
        final ab = b.b - b.a;
        final upH = ab.lengthSquared < 1e-9 ? up : ab.normalized;
        r.capsule(b.a, b.b, b.r * look.headScale, (n, p) => _headColor(n, upH, face, look),
            flat: b.flat, gloss: 0.28, zBias: 0.2);
      case Part.hair:
        // Tek saç sistemi: başın üstünde ve arkasında duran saç hacmi (iskelette yerel
        // konumlu, karakterle döner). Kel ve kazınmışta yok.
        final hs = look.hairStyle;
        if (hs == HairStyle.bald || hs == HairStyle.buzz) continue;
        if (hs == HairStyle.mohawk) {
          // Mohikan: yanlar kazınmış, tepede önden arkaya bir sırt.
          final c = b.a + up * (b.r * 0.55);
          r.capsule(c + face * (b.r * 0.55), c - face * (b.r * 0.75) - up * (b.r * 0.15), b.r * 0.3, null,
              color: look.hair, rb: b.r * 0.22, gloss: 0.3, zBias: 0.25);
          continue;
        }
        final rr = b.r * switch (hs) { HairStyle.curly => 1.08, HairStyle.afro => 1.4, _ => 1.0 };
        final cc = hs == HairStyle.afro ? b.a + up * (b.r * 0.2) : b.a;
        r.capsule(cc, cc, rr, null, color: look.hair, gloss: 0.3, zBias: 0.25);
        if (look.hairStyle == HairStyle.long) {
          // Uzun saç: ensede tek, geniş ve yassı bir kütle (ayrı tutamlar değil).
          final top = b.a - face * (rr * 0.35);
          r.capsule(top, top - up * 0.14 - face * 0.02, rr * 0.92, null,
              color: look.hair, rb: rr * 0.7, flat: 0.6, gloss: 0.3, zBias: 0.24);
        }
        if (look.hairStyle == HairStyle.curly) {
          // Kıvırcık: yalnızca arka ve üst yarıda küçük tutamlar.
          for (var i = 0; i < 6; i++) {
            final a = i * math.pi / 5;
            final d = side * (math.cos(a) * rr * 0.75) - face * (math.sin(a) * rr * 0.5) + up * (rr * 0.55);
            r.capsule(b.a + d, b.a + d, rr * 0.32, null, color: look.hair, gloss: 0.2, zBias: 0.26);
          }
        }
      case Part.eye:
        r.capsule(b.a, b.b, b.r * look.eyeScale, null,
            color: const Color(0xFFFFFFFF), gloss: 0.6, ink: false, zBias: 0.3);
      case Part.pupil:
        r.capsule(b.a, b.b, b.r * (0.9 + 0.1 * look.eyeScale), null,
            color: const Color(0xFF1A1220), gloss: 1, ink: false, zBias: 0.32);
      case Part.brow:
        r.capsule(b.a, b.b, b.r * look.browScale, null,
            color: shade(look.hair, -0.25), ink: false, zBias: 0.3);
      case Part.mouth:
        r.capsule(b.a, b.b, b.r, null, color: const Color(0xFF4A1416), gloss: 0.3, ink: false, zBias: 0.3);
      case Part.neck when b.cosmetic:
        // Burun (iki uçlu) ve kulaklar (tek nokta). Kulak küçük, başa yakın, ten renginde.
        final ear = (b.b - b.a).lengthSquared < 1e-9;
        r.capsule(ear ? b.a + (headC - b.a) * 0.25 : b.a, ear ? b.a + (headC - b.a) * 0.25 : b.b,
            ear ? b.r * 0.72 : b.r, null,
            color: ear ? shade(skin, -0.06) : skin, rb: ear ? null : b.rb, gloss: 0.2, ink: false,
            zBias: ear ? 0.18 : 0.28);
      default:
    }
  }
  r.endGroup();
}

/// Baş derisi: saç çizgisi ve yüz, karakterin kendi eksenlerine göre ([up] başın
/// yukarısı, [face] yüzün baktığı yön) boyanır; karakter dönünce yüz de döner.
Color _headColor(Vec3 n, Vec3 up, Vec3 face, Look look) {
  final side = up.cross(face).normalized;
  final ny = n.dot(up), ax = n.dot(side).abs();
  final nf = n.dot(face); // + yüz tarafı, − ense
  // Sakal, bıyık, keçi sakal ve kirli sakal (yüzün alt kısmı).
  final fh = look.facialHair;
  if (fh != FacialHair.none) {
    final jaw = nf > -0.15 && ny < -0.2;
    final sideburn = ax > 0.62 && ny < 0.05 && nf > -0.35 && nf < 0.6;
    final lip = nf > 0.72 && ny > -0.3 && ny < -0.17 && ax < 0.38;
    final chin = nf > 0.45 && ny < -0.42 && ax < 0.3;
    final dark = shade(look.hair, -0.1);
    switch (fh) {
      case FacialHair.beard when jaw || sideburn || lip:
        return dark;
      case FacialHair.stubble when jaw || sideburn || lip:
        return Color.lerp(look.skin, dark, 0.45)!;
      case FacialHair.mustache when lip:
        return dark;
      case FacialHair.goatee when chin || lip:
        return dark;
      default:
    }
  }
  final bool hair = switch (look.hairStyle) {
    HairStyle.bald => false,
    // Mohikan: yanlar kazınmış (ten), yalnızca tepede ince şerit.
    HairStyle.mohawk => ny > 0.2 && ax < 0.22,
    HairStyle.afro => ny > 0.15 || (nf < 0.1 && ny > -0.5) || (ax > 0.7 && ny > -0.2),
    HairStyle.short || HairStyle.buzz =>
      ny > 0.42 - 0.12 * ax || (nf < -0.2 && ny > -0.25) || (ax > 0.82 && ny > 0.15 && nf < 0.4),
    HairStyle.long => ny > 0.36 || (nf < 0.05 && ny > -0.8) || (ax > 0.7 && ny > -0.55 && nf < 0.5),
    HairStyle.curly => ny > 0.3 - 0.1 * ax || (nf < -0.1 && ny > -0.3) || (ax > 0.75 && ny > 0.05),
  };
  if (!hair) return look.skin;
  if (look.hairStyle == HairStyle.buzz) return Color.lerp(look.hair, look.skin, 0.45)!;
  return look.hair;
}

final Map<BodyMesh, Int32List> _noColorCache = {};
Int32List _noColors(BodyMesh bm) => _noColorCache.putIfAbsent(bm, () => Int32List(bm.mesh.vertexCount));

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
    {bool fire = false, BallDesign? design, double radius = BallPhysics.radius}) {
  final d = design ?? BallDesign.all.first;
  final cs = math.cos(spinAngle), ss = math.sin(spinAngle);
  final cr = math.cos(rollAngle), sr = math.sin(rollAngle);
  // Dünya normalini topun yerel eksenine çevir (önce yuvarlanma, sonra falso dönüşü).
  Vec3 local(Vec3 n) {
    final x1 = n.x * cs - n.z * ss, z1 = n.x * ss + n.z * cs;
    final y2 = n.y * cr - z1 * sr, z2 = n.y * sr + z1 * cr;
    return Vec3(x1, y2, z2);
  }

  r.sphere(pos, radius, (n, _) {
    final c = d.paint(local(n));
    return fire ? Color.lerp(c, const Color(0xFFFFB347), 0.35)! : c;
  }, gloss: d.gloss, segments: 20);
}

/// Direkler ve üst direk: parlak beyaz boru.
void drawPosts(Renderer3D r, List<Bone> posts, {Color color = const Color(0xFFF4F6F8)}) {
  for (final p in posts) {
    r.capsule(p.a, p.b, p.r, null, color: color, gloss: 0.9);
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

// ---------- Vücut palet dokusu ----------
// Üç sütun: kol (omuz → dirsek → bilek → el), gövde (dinlenme yüksekliği), bacak
// (kalça → diz → bilek → ayak). Komşu bölgeler komşu sütunlarda olduğu için
// birleşim yerlerinde renk karışmaz.
const _palW = 16.0, _palH = 1024.0;
const _armRange = (0.0, 3.0), _torsoRange = (-0.25, 0.85), _legRange = (0.0, 3.0);

final Map<BodyMesh, Float64List> _uvCache = {};
Float64List _uvFor(BodyMesh bm) => _uvCache.putIfAbsent(bm, () {
      final n = bm.mesh.vertexCount;
      final uv = Float64List(n * 2);
      double v(double s, (double, double) r) => ((s - r.$1) / (r.$2 - r.$1)).clamp(0.0, 1.0) * _palH;
      for (var i = 0; i < n; i++) {
        final t = bm.along[i];
        final (col, s, range) = switch (bm.region[i]) {
          // Omuz kökü (kolun ilk %25'i) gövde sütununda boyanır: dikişte renk geçişi olmasın.
          3 || 6 => (0, t, _armRange),
          4 || 7 => (0, 1 + t, _armRange),
          5 || 8 => (0, 2.3, _armRange),
          9 || 12 => (2, t, _legRange),
          10 || 13 => (2, 1 + t, _legRange),
          11 || 14 => (2, 2.5, _legRange),
          _ => (1, bm.restY[i], _torsoRange),
        };
        uv[i * 2] = col * _palW + _palW / 2;
        uv[i * 2 + 1] = v(s, range);
      }
      return uv;
    });

final Map<String, Image> _palCache = {};
Image _palette(Look look) {
  final kit = look.kit;
  final key = '${kit.shirt.toARGB32()}-${kit.shorts.toARGB32()}-${kit.socks.toARGB32()}-'
      '${look.skin.toARGB32()}-${look.boots.toARGB32()}-${look.keeper}';
  return _palCache.putIfAbsent(key, () {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final p = Paint();
    void band(int col, (double, double) range, double from, double to, Color color) {
      double y(double s) => ((s - range.$1) / (range.$2 - range.$1)).clamp(0.0, 1.0) * _palH;
      p.color = color;
      c.drawRect(Rect.fromLTRB(col * _palW, y(from), (col + 1) * _palW, y(to)), p);
    }

    final trim = kit.trim, skin = look.skin;
    const white = Color(0xFFF4F4F4), glove = Color(0xFFFF7A1A);
    // Kol: kısa kollu forma, kol ağzı şeridi, ten; kalecide uzun kol, bilek bandı, eldiven.
    if (look.keeper) {
      band(0, _armRange, 0, 1.84, kit.shirt);
      band(0, _armRange, 1.84, 2.0, white);
      band(0, _armRange, 2.0, 3.0, glove);
    } else {
      band(0, _armRange, 0, 0.5, kit.shirt);
      band(0, _armRange, 0.5, 0.57, trim);
      band(0, _armRange, 0.57, 3.0, skin);
    }
    // Gövde: şort, forma, yaka, boyun.
    band(1, _torsoRange, -0.25, 0.1, kit.shorts);
    band(1, _torsoRange, 0.1, 0.5, kit.shirt);
    band(1, _torsoRange, 0.5, 0.525, trim);
    band(1, _torsoRange, 0.525, 0.85, skin);
    // Bacak: şort, şort kenarı, ten, çorap bandı, çorap, krampon.
    band(2, _legRange, 0, 0.44, kit.shorts);
    band(2, _legRange, 0.44, 0.48, trim);
    band(2, _legRange, 0.48, 1.07, skin);
    band(2, _legRange, 1.07, 1.13, trim);
    band(2, _legRange, 1.13, 1.93, kit.socks);
    band(2, _legRange, 1.93, 3.0, look.boots);
    // Kumaş ve ten dokusu: ince, rastgele lif ve gözenek noktaları (bir kez, deterministik).
    final rng = math.Random(5);
    final grain = Paint();
    for (var i = 0; i < 1400; i++) {
      final x = rng.nextDouble() * 3 * _palW, y = rng.nextDouble() * _palH;
      grain.color = Color.fromARGB(14 + rng.nextInt(14), 0, 0, 0);
      c.drawCircle(Offset(x, y), 0.5 + rng.nextDouble() * 0.5, grain);
    }
    // Forma dikiş çizgisi (ortadan dikey, ince) ve şort kenar dikişi.
    final seam = Paint()..color = const Color(0x33000000)..strokeWidth = 1;
    c.drawLine(const Offset(_palW * 1 + 2, 0), Offset(_palW * 1 + 2, _palH), seam);
    return rec.endRecording().toImageSync(3 * _palW.toInt(), _palH.toInt());
  });
}


/// Yüz özelliği mi (göz, göz bebeği, kaş, ağız, burun/kulak)?
bool _isFeature(Bone b) =>
    b.part == Part.eye || b.part == Part.pupil || b.part == Part.brow || b.part == Part.mouth ||
    (b.part == Part.neck && b.cosmetic);
