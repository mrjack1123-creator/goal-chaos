import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../physics/camera.dart';
import '../physics/vec3.dart';

/// Sahnenin ışığı: güneş + gökyüzü/zemin ortam ışığı.
class Lighting {
  /// Güneşe doğru birim yön (kameranın arkasından, sol üstten).
  final Vec3 sun;
  final Color sunColor;
  final Color skyAmbient;
  final Color groundAmbient;
  final double specular;

  const Lighting({
    this.sun = const Vec3(-0.8, 0.55, 0.12),
    this.sunColor = const Color(0xFFFFF1DA),
    this.skyAmbient = const Color(0xFF8FB4E6),
    this.groundAmbient = const Color(0xFF4C6A3A),
    this.specular = 0.35,
  });

  Vec3 get sunDir => sun.normalized;
}

/// Bir yüzeyin rengi: düz renk ya da noktaya/yöne göre değişen desen.
typedef Albedo = Color Function(Vec3 normal, Vec3 position);

/// Canvas üzerinde çalışan küçük bir 3B çizici.
///
/// Kapsül ve küreleri üçgen ağına çevirir, her köşeyi güneş + ortam ışığı +
/// parlama + kenar ışığıyla aydınlatır, arkaya bakan yüzleri atar, üçgenleri
/// uzaktan yakına sıralar ve tek bir `drawVertices` çağrısıyla çizer.
class Renderer3D {
  final Camera cam;
  final Lighting light;

  final List<_Tri> _tris = [];
  final List<_Batch> _batches = [];

  Renderer3D(this.cam, {this.light = const Lighting()});

  late final Vec3 _l = light.sunDir;

  // ---------- Şekiller ----------

  /// Kapsül (a == b ise küre). [gloss] parlaklık (0 mat … 1 parlak).
  /// [rb]: b ucundaki yarıçap (incelen uzuv). [flat]: önden arkaya basıklık (dünya z).
  void capsule(Vec3 a, Vec3 b, double r, Albedo albedo,
      {double gloss = 0.3, double? rb, double flat = 1}) {
    final r2 = rb ?? r;
    final mid = a.lerp(b, 0.5);
    final px = math.max(r, r2) * cam.pixelsPerMeter(mid);
    if (px < 0.6) return;
    final seg = px < 3 ? 6 : (px < 8 ? 12 : (px < 20 ? 16 : 22));
    final lat = px < 3 ? 2 : (px < 10 ? 4 : 6);

    var axis = b - a;
    final len = axis.length;
    axis = len < 1e-9 ? const Vec3(0, 1, 0) : axis * (1 / len);
    final ref = axis.y.abs() < 0.9 ? const Vec3(0, 1, 0) : const Vec3(1, 0, 0);
    final p = axis.cross(ref).normalized;
    final q = axis.cross(p);

    // Halkalar: a ucundaki yarım küre (aşağıdan), silindir, b ucundaki yarım küre.
    // Konik kısmın eğimi: normaller uca doğru biraz eğilir.
    final slope = len < 1e-6 ? 0.0 : math.atan((r - r2) / len);
    final rings = <(Vec3 center, double elev, double rad)>[];
    for (var i = 0; i <= lat; i++) {
      rings.add((a, -math.pi / 2 + (math.pi / 2 + slope) * i / lat, r));
    }
    // Silindir boyunca ara halkalar: renk geçişleri (şort, benek) keskin kalsın.
    final lenPx = len * cam.pixelsPerMeter(mid);
    final along = (lenPx / 5).clamp(1, 14).round();
    for (var i = 1; i < along; i++) {
      rings.add((a.lerp(b, i / along), slope, r + (r2 - r) * i / along));
    }
    for (var i = 0; i <= lat; i++) {
      rings.add((b, slope + (math.pi / 2 - slope) * i / lat, r2));
    }

    final pos = <List<Vec3>>[], nor = <List<Vec3>>[];
    for (final (center, elev, rad) in rings) {
      final ce = math.cos(elev), se = math.sin(elev);
      final rp = <Vec3>[], rn = <Vec3>[];
      for (var j = 0; j < seg; j++) {
        final t = j / seg * 2 * math.pi;
        final n = (p * (math.cos(t) * ce)) + (q * (math.sin(t) * ce)) + (axis * se);
        // Konik kısımda halka yarıçapı düz kalır, normal eğilir.
        final radial = (p * math.cos(t)) + (q * math.sin(t));
        final off = center == a || center == b ? n * rad : radial * rad;
        var v = center + off;
        var nn = n;
        if (flat != 1) {
          v = Vec3(v.x, v.y, center.z + (v.z - center.z) * flat);
          nn = Vec3(n.x, n.y, n.z / flat).normalized;
        }
        rn.add(nn);
        rp.add(v);
      }
      pos.add(rp);
      nor.add(rn);
    }
    _grid(pos, nor, albedo, gloss);
    _endBatch(mid, math.max(r, r2));
  }

  /// Bir şeklin üçgenlerini tek parça olarak sakla: şekiller kendi aralarında
  /// merkez derinliğine göre sıralanır (iç içe geçen parçalarda titreşme olmaz).
  void _endBatch(Vec3 center, double r) {
    if (_tris.isEmpty) return;
    final z = cam.toCamera(center).z - r * 0.5;
    _batches.add(_Batch(List.of(_tris), z));
    _tris.clear();
  }

  /// Küre; [orient] desenin dönüşü için normali yerelden dünyaya çevirir.
  void sphere(Vec3 c, double r, Albedo albedo, {double gloss = 0.5, int? segments}) {
    final px = r * cam.pixelsPerMeter(c);
    if (px < 0.6) return;
    final seg = segments ?? (px < 4 ? 8 : (px < 12 ? 14 : 20));
    final lat = seg ~/ 2;
    final pos = <List<Vec3>>[], nor = <List<Vec3>>[];
    for (var i = 0; i <= lat; i++) {
      final elev = -math.pi / 2 + math.pi * i / lat;
      final ce = math.cos(elev), se = math.sin(elev);
      final rp = <Vec3>[], rn = <Vec3>[];
      for (var j = 0; j < seg; j++) {
        final t = j / seg * 2 * math.pi;
        final n = Vec3(math.cos(t) * ce, se, math.sin(t) * ce);
        rn.add(n);
        rp.add(c + n * r);
      }
      pos.add(rp);
      nor.add(rn);
    }
    _grid(pos, nor, albedo, gloss);
    _endBatch(c, r);
  }

  /// Halka ızgarasını üçgenlere böler.
  void _grid(List<List<Vec3>> pos, List<List<Vec3>> nor, Albedo albedo, double gloss) {
    final rows = pos.length, seg = pos[0].length;
    // Köşeleri bir kez aydınlat ve izdüşür.
    final screen = <List<Offset?>>[], col = <List<int>>[], depth = <List<double>>[];
    for (var i = 0; i < rows; i++) {
      final s = <Offset?>[], cc = <int>[], dd = <double>[];
      for (var j = 0; j < seg; j++) {
        final cp = cam.toCamera(pos[i][j]);
        if (cp.z < 0.3) {
          s.add(null);
        } else {
          s.add(cam.projectCamera(cp));
        }
        dd.add(cp.z);
        cc.add(_shade(nor[i][j], pos[i][j], albedo(nor[i][j], pos[i][j]), gloss));
      }
      screen.add(s);
      col.add(cc);
      depth.add(dd);
    }
    final camPos = cam.pos;
    for (var i = 0; i < rows - 1; i++) {
      for (var j = 0; j < seg; j++) {
        final j2 = (j + 1) % seg;
        // Arkaya bakan dörtgeni at.
        final n = nor[i][j] + nor[i + 1][j2];
        final toCam = camPos - pos[i][j];
        if (n.dot(toCam) < 0) continue;
        _quad(screen, col, depth, i, j, i + 1, j2);
      }
    }
  }

  void _quad(List<List<Offset?>> s, List<List<int>> c, List<List<double>> d, int i0, int j0,
      int i1, int j1) {
    final a = s[i0][j0], b = s[i0][j1], cc = s[i1][j1], dd = s[i1][j0];
    if (a == null || b == null || cc == null || dd == null) return;
    final z = (d[i0][j0] + d[i0][j1] + d[i1][j1] + d[i1][j0]) / 4;
    _tris.add(_Tri(a, b, cc, c[i0][j0], c[i0][j1], c[i1][j1], z));
    _tris.add(_Tri(a, cc, dd, c[i0][j0], c[i1][j1], c[i1][j0], z));
  }

  /// Köşe rengi: ortam (gökyüzü/zemin) + güneş + parlama + kenar ışığı.
  int _shade(Vec3 n, Vec3 p, Color albedo, double gloss) {
    final hemi = (n.y * 0.5 + 0.5);
    final sky = light.skyAmbient, gnd = light.groundAmbient, sun = light.sunColor;
    double amb(double s, double g) => (g + (s - g) * hemi) * 0.55;
    final diff = math.max(0.0, n.dot(_l)) * 1.0;
    // Yere yakın yüzeyler biraz kararır (yumuşak ortam gölgesi).
    final ao = 0.72 + 0.28 * (p.y / 0.45).clamp(0.0, 1.0);
    final view = (cam.pos - p).normalized;
    final half = (_l + view).normalized;
    final spec = gloss * light.specular * math.pow(math.max(0.0, n.dot(half)), 10 + 50 * gloss);
    final rim = math.pow(1 - math.max(0.0, n.dot(view)), 3) * 0.25;

    double ch(double a, double s, double g, double sc) =>
        (a * (amb(s, g) * ao + sc * diff) + spec + rim * s).clamp(0.0, 1.0);
    final r = ch(albedo.r, sky.r, gnd.r, sun.r);
    final g = ch(albedo.g, sky.g, gnd.g, sun.g);
    final b = ch(albedo.b, sky.b, gnd.b, sun.b);
    return (0xFF << 24) | ((r * 255).round() << 16) | ((g * 255).round() << 8) | (b * 255).round();
  }

  // ---------- Çizim ----------

  /// Biriken bütün üçgenleri uzaktan yakına çizer ve listeyi boşaltır.
  void flush(Canvas canvas) {
    if (_batches.isEmpty) return;
    _batches.sort((a, b) => b.z.compareTo(a.z));
    final all = <_Tri>[];
    for (final bt in _batches) {
      bt.tris.sort((a, b) => b.z.compareTo(a.z));
      all.addAll(bt.tris);
    }
    _batches.clear();
    final n = all.length;
    final positions = Float32List(n * 6);
    final colors = Int32List(n * 3);
    for (var i = 0; i < n; i++) {
      final t = all[i];
      positions[i * 6] = t.a.dx;
      positions[i * 6 + 1] = t.a.dy;
      positions[i * 6 + 2] = t.b.dx;
      positions[i * 6 + 3] = t.b.dy;
      positions[i * 6 + 4] = t.c.dx;
      positions[i * 6 + 5] = t.c.dy;
      colors[i * 3] = t.ca;
      colors[i * 3 + 1] = t.cb;
      colors[i * 3 + 2] = t.cc;
    }
    final v = Vertices.raw(VertexMode.triangles, positions, colors: colors);
    canvas.drawVertices(v, BlendMode.dst, Paint());
    v.dispose();
  }

  // ---------- Gölgeler ----------

  /// Bir kapsülün yere düşen gölgesi (güneş yönünde). Her gölge ayrı bir yol;
  /// hepsi tek katmanda çizilir, böylece üst üste binenler koyulaşmaz ve birbirini silmez.
  Path shadowOf(Vec3 a, Vec3 b, double r) {
    Vec3 ground(Vec3 p) => Vec3(p.x - _l.x * p.y / _l.y, 0.01, p.z - _l.z * p.y / _l.y);
    final ga = ground(a), gb = ground(b);
    // Yerdeki kapsül gölgesi tek bir dışbükey çokgen: gb çevresinde yarım daire,
    // ga çevresinde öteki yarım daire.
    var d = gb - ga;
    d = d.length < 1e-4 ? const Vec3(1, 0, 0) : d.normalized;
    final side = Vec3(-d.z, 0, d.x);
    final pts = <Offset>[];
    for (var i = 0; i <= 8; i++) {
      final t = -math.pi / 2 + math.pi * i / 8;
      pts.add(cam.project(gb + (d * math.cos(t) + side * math.sin(t)) * r));
    }
    for (var i = 0; i <= 8; i++) {
      final t = math.pi / 2 + math.pi * i / 8;
      pts.add(cam.project(ga + (d * math.cos(t) + side * math.sin(t)) * r));
    }
    return Path()..addPolygon(pts, true);
  }
}

class _Batch {
  final List<_Tri> tris;
  final double z;
  _Batch(this.tris, this.z);
}

class _Tri {
  final Offset a, b, c;
  final int ca, cb, cc;
  final double z;
  _Tri(this.a, this.b, this.c, this.ca, this.cb, this.cc, this.z);
}

/// Düz renkli yüzey.
Albedo solid(Color c) => (_, _) => c;
