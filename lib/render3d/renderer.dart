import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../physics/camera.dart';
import '../physics/vec3.dart';

/// Sahnenin ışığı: güneş + gökyüzü/zemin ortam ışığı.
class Lighting {
  /// Güneşe doğru birim yön (soldan, biraz arkadan).
  final Vec3 sun;
  final Color sunColor;
  final Color skyAmbient;
  final Color groundAmbient;
  final double specular;

  /// Arkadan gelen renkli kenar ışığı (silüeti parlatır).
  final Color rimColor;

  /// Mürekkep kenar çizgisinin rengi.
  final Color ink;

  /// Sıcak ana ışık, soğuk mor gölgeler, turkuaz kenar ışığı: canlı, çizgi roman havası.
  const Lighting({
    this.sun = const Vec3(-0.62, 0.62, -0.48),
    this.sunColor = const Color(0xFFFFE9C8),
    this.skyAmbient = const Color(0xFF9A8CE0),
    this.groundAmbient = const Color(0xFF3B2A55),
    this.specular = 0.5,
    this.rimColor = const Color(0xFF7FE6FF),
    this.ink = const Color(0xFF160B1C),
  });

  Vec3 get sunDir => sun.normalized;
}

/// Bir yüzeyin rengi: noktaya/yöne göre değişen desen.
/// Tek renkli yüzeylerde bunun yerine `color` verilir (çok daha hızlı).
typedef Albedo = Color Function(Vec3 normal, Vec3 position);

/// Canvas üzerinde çalışan küçük bir 3B çizici.
///
/// Kapsül ve küreleri üçgen ağına çevirir, her köşeyi güneş + ortam ışığı +
/// parlama + kenar ışığıyla aydınlatır, arkaya bakan yüzleri atar. Her şekil
/// (dışbükey olduğu için) kendi içinde sıralama istemez; şekiller merkez
/// derinliğine göre sıralanır ve hepsi tek bir `drawVertices` çağrısıyla çizilir.
///
/// Hız için köşe başına nesne oluşturulmaz: hesaplar düz sayı dizilerinde yapılır.
class Renderer3D {
  final Camera cam;
  final Lighting light;

  final List<_Batch> _batches = [];

  // Işık (önceden hesaplanmış).
  late final double _lx, _ly, _lz;
  late final double _skR, _skG, _skB, _gnR, _gnG, _gnB, _suR, _suG, _suB, _rmR, _rmG, _rmB;
  late final Paint _inkPaint = Paint()
    ..color = light.ink
    ..isAntiAlias = true;

  // Kamera.
  late final double _cx = cam.pos.x, _cy = cam.pos.y, _cz = cam.pos.z;
  late final double _sin = cam.sinYaw, _cos = cam.cosYaw, _f = cam.focal;
  late final double _w2 = cam.width / 2, _py = cam.principalY;

  // Köşe tamponları (yeniden kullanılır).
  var _cap = 0;
  var _wx = Float64List(0), _wy = Float64List(0), _wz = Float64List(0);
  var _nx = Float64List(0), _ny = Float64List(0), _nz = Float64List(0);
  var _sx = Float64List(0), _sy = Float64List(0), _dz = Float64List(0);
  var _col = Int32List(0);

  Renderer3D(this.cam, {this.light = const Lighting()}) {
    final l = light.sunDir;
    _lx = l.x;
    _ly = l.y;
    _lz = l.z;
    _skR = light.skyAmbient.r;
    _skG = light.skyAmbient.g;
    _skB = light.skyAmbient.b;
    _gnR = light.groundAmbient.r;
    _gnG = light.groundAmbient.g;
    _gnB = light.groundAmbient.b;
    _suR = light.sunColor.r;
    _suG = light.sunColor.g;
    _suB = light.sunColor.b;
    _rmR = light.rimColor.r;
    _rmG = light.rimColor.g;
    _rmB = light.rimColor.b;
  }

  static double _ss(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// Mürekkep hattı: iki ucun ekran konumu ve yarıçapı (piksel).
  _Ink? _inkFor(Vec3 a, Vec3 b, double r, double r2) {
    final ca = cam.toCamera(a), cb = cam.toCamera(b);
    if (ca.z < 0.3 || cb.z < 0.3) return null;
    final pa = cam.projectCamera(ca), pb = cam.projectCamera(cb);
    final ra = r * _f / ca.z, rb = r2 * _f / cb.z;
    final w = (0.022 * _f / ((ca.z + cb.z) / 2)).clamp(0.9, 2.6);
    return _Ink(pa, pb, ra + w, rb + w);
  }

  void _ensure(int n) {
    if (n <= _cap) return;
    _cap = math.max(n, _cap * 2);
    _wx = Float64List(_cap);
    _wy = Float64List(_cap);
    _wz = Float64List(_cap);
    _nx = Float64List(_cap);
    _ny = Float64List(_cap);
    _nz = Float64List(_cap);
    _sx = Float64List(_cap);
    _sy = Float64List(_cap);
    _dz = Float64List(_cap);
    _col = Int32List(_cap);
  }

  double _ppm(double x, double y, double z) {
    final d = (x - _cx) * _sin + (z - _cz) * _cos;
    return _f / (d < 0.3 ? 0.3 : d);
  }

  static final Map<int, (Float64List, Float64List)> _trig = {};
  static (Float64List, Float64List) _circle(int seg) => _trig.putIfAbsent(seg, () {
        final c = Float64List(seg), s = Float64List(seg);
        for (var j = 0; j < seg; j++) {
          final t = j / seg * 2 * math.pi;
          c[j] = math.cos(t);
          s[j] = math.sin(t);
        }
        return (c, s);
      });

  // ---------- Şekiller ----------

  /// Kapsül (a == b ise küre). [rb]: b ucundaki yarıçap (incelen uzuv).
  /// [flat]: önden arkaya basıklık (dünya z). [bands]: boyunca renk değişiyorsa
  /// (şort, çorap bandı) kaç ara halka gerektiği.
  void capsule(Vec3 a, Vec3 b, double r, Albedo? albedo,
      {Color? color, double gloss = 0.3, double? rb, double flat = 1, int bands = 1, bool ink = true}) {
    final r2 = rb ?? r;
    final mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2, mz = (a.z + b.z) / 2;
    final px = math.max(r, r2) * _ppm(mx, my, mz);
    if (px < 0.5) return;
    // Ekrandaki boyuta göre ayrıntı: küçük parçaya az üçgen.
    final seg = px < 2.5 ? 5 : (px < 5 ? 7 : (px < 10 ? 9 : (px < 20 ? 12 : 16)));
    final lat = px < 4 ? 1 : (px < 8 ? 2 : 3);

    var ax = b.x - a.x, ay = b.y - a.y, az = b.z - a.z;
    final len = math.sqrt(ax * ax + ay * ay + az * az);
    if (len < 1e-9) {
      ax = 0;
      ay = 1;
      az = 0;
    } else {
      ax /= len;
      ay /= len;
      az /= len;
    }
    // Eksene dik iki birim vektör: p = axis × ref, q = axis × p.
    final rx = ay.abs() < 0.9 ? 0.0 : 1.0, ry = ay.abs() < 0.9 ? 1.0 : 0.0;
    var pxv = ay * 0 - az * ry, pyv = az * rx - ax * 0, pzv = ax * ry - ay * rx;
    final pl = math.sqrt(pxv * pxv + pyv * pyv + pzv * pzv);
    pxv /= pl;
    pyv /= pl;
    pzv /= pl;
    final qx = ay * pzv - az * pyv, qy = az * pxv - ax * pzv, qz = ax * pyv - ay * pxv;

    final along = len < 1e-9 ? 0 : (bands <= 1 ? 0 : bands - 1);
    final rings = (lat + 1) * 2 + along;
    _ensure(rings * seg);
    final (cs, sn) = _circle(seg);
    final slope = len < 1e-6 ? 0.0 : math.atan((r - r2) / len);

    var k = 0;
    void ring(double ccx, double ccy, double ccz, double elev, double rad, bool cap) {
      final ce = math.cos(elev), se = math.sin(elev);
      for (var j = 0; j < seg; j++) {
        final rcx = pxv * cs[j] + qx * sn[j];
        final rcy = pyv * cs[j] + qy * sn[j];
        final rcz = pzv * cs[j] + qz * sn[j];
        var nx = rcx * ce + ax * se, ny = rcy * ce + ay * se, nz = rcz * ce + az * se;
        // Uçlarda küre yüzeyi; gövdede halka yarıçapı düz, normal eğik (konik).
        final vx = ccx + (cap ? nx : rcx) * rad;
        final vy = ccy + (cap ? ny : rcy) * rad;
        var vz = ccz + (cap ? nz : rcz) * rad;
        if (flat != 1) {
          vz = ccz + (vz - ccz) * flat;
          nz /= flat;
          final l = math.sqrt(nx * nx + ny * ny + nz * nz);
          nx /= l;
          ny /= l;
          nz /= l;
        }
        _wx[k] = vx;
        _wy[k] = vy;
        _wz[k] = vz;
        _nx[k] = nx;
        _ny[k] = ny;
        _nz[k] = nz;
        k++;
      }
    }

    for (var i = 0; i <= lat; i++) {
      ring(a.x, a.y, a.z, -math.pi / 2 + (math.pi / 2 + slope) * i / lat, r, true);
    }
    for (var i = 1; i <= along; i++) {
      final t = i / (along + 1);
      ring(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t, slope,
          r + (r2 - r) * t, false);
    }
    for (var i = 0; i <= lat; i++) {
      ring(b.x, b.y, b.z, slope + (math.pi / 2 - slope) * i / lat, r2, true);
    }
    _emit(k ~/ seg, seg, albedo, color, gloss, mx, my, mz, math.max(r, r2), ink ? _inkFor(a, b, r, r2) : null);
  }

  /// Küre (desenli top gibi).
  void sphere(Vec3 c, double r, Albedo? albedo, {Color? color, double gloss = 0.5, int? segments}) {
    final px = r * _ppm(c.x, c.y, c.z);
    if (px < 0.5) return;
    final seg = segments ?? (px < 4 ? 7 : (px < 12 ? 12 : 16));
    final lat = seg ~/ 2;
    _ensure((lat + 1) * seg);
    final (cs, sn) = _circle(seg);
    var k = 0;
    for (var i = 0; i <= lat; i++) {
      final elev = -math.pi / 2 + math.pi * i / lat;
      final ce = math.cos(elev), se = math.sin(elev);
      for (var j = 0; j < seg; j++) {
        final nx = cs[j] * ce, ny = se, nz = sn[j] * ce;
        _wx[k] = c.x + nx * r;
        _wy[k] = c.y + ny * r;
        _wz[k] = c.z + nz * r;
        _nx[k] = nx;
        _ny[k] = ny;
        _nz[k] = nz;
        k++;
      }
    }
    _emit(lat + 1, seg, albedo, color, gloss, c.x, c.y, c.z, r, _inkFor(c, c, r, r));
  }

  /// Köşeleri aydınlat, izdüşür; görünen dörtgenleri bir parça olarak sakla.
  void _emit(int rows, int seg, Albedo? albedo, Color? color, double gloss, double mx, double my,
      double mz, double r, _Ink? ink) {
    final n = rows * seg;
    final shin = 10 + 50 * gloss, specK = gloss * light.specular;
    final cr = color?.r ?? 0, cg = color?.g ?? 0, cb = color?.b ?? 0;
    for (var i = 0; i < n; i++) {
      final x = _wx[i], y = _wy[i], z = _wz[i];
      final dx = x - _cx, dy = y - _cy, dzw = z - _cz;
      final camX = dx * _cos - dzw * _sin;
      final camZ = dx * _sin + dzw * _cos;
      _dz[i] = camZ;
      if (camZ >= 0.3) {
        _sx[i] = _w2 + _f * camX / camZ;
        _sy[i] = _py - _f * dy / camZ;
      }
      final nx = _nx[i], ny = _ny[i], nz = _nz[i];
      double ar, ag, ab;
      if (albedo == null) {
        ar = cr;
        ag = cg;
        ab = cb;
      } else {
        final c = albedo(Vec3(nx, ny, nz), Vec3(x, y, z));
        ar = c.r;
        ag = c.g;
        ab = c.b;
      }
      // Işık: ortam (gök/zemin) + güneş + parlama + kenar ışığı + yere yakın kararma.
      final hemi = ny * 0.5 + 0.5;
      final ao = 0.72 + 0.28 * (y / 0.45).clamp(0.0, 1.0);
      // Cel ışık: gölge, ara ton ve aydınlık arasında keskin geçişler.
      final lam = nx * _lx + ny * _ly + nz * _lz;
      final diff = 0.5 * _ss(-0.05, 0.08, lam) + 0.5 * _ss(0.42, 0.55, lam);
      var vx = -dx, vy = -dy, vz = -dzw;
      final vl = math.sqrt(vx * vx + vy * vy + vz * vz);
      vx /= vl;
      vy /= vl;
      vz /= vl;
      var hx = _lx + vx, hy = _ly + vy, hz = _lz + vz;
      final hl = math.sqrt(hx * hx + hy * hy + hz * hz);
      final nh = math.max(0.0, (nx * hx + ny * hy + nz * hz) / hl);
      final spec = specK * _ss(0.45, 0.6, math.pow(nh, shin).toDouble()) * 1.3;
      final double edge = 1 - math.max(0.0, nx * vx + ny * vy + nz * vz);
      // Renkli kenar ışığı: güneşe bakmayan kenarlarda daha belirgin.
      final rim = _ss(0.52, 0.7, edge) * (0.5 - 0.3 * diff);
      int ch(double a, double sk, double gn, double su, double rm) {
        final amb = (gn + (sk - gn) * hemi) * 0.62 * ao;
        final v = a * (amb + su * diff * 0.95) + spec + rim * rm;
        return (v < 0 ? 0 : (v > 1 ? 1 : v) * 255).round();
      }

      _col[i] = 0xFF000000 |
          (ch(ar, _skR, _gnR, _suR, _rmR) << 16) |
          (ch(ag, _skG, _gnG, _suG, _rmG) << 8) |
          ch(ab, _skB, _gnB, _suB, _rmB);
    }

    // Görünen dörtgenler → üçgenler.
    final maxTris = (rows - 1) * seg * 2;
    final pos = Float32List(maxTris * 6);
    final col = Int32List(maxTris * 3);
    var t = 0;
    void tri(int i0, int i1, int i2) {
      pos[t * 6] = _sx[i0];
      pos[t * 6 + 1] = _sy[i0];
      pos[t * 6 + 2] = _sx[i1];
      pos[t * 6 + 3] = _sy[i1];
      pos[t * 6 + 4] = _sx[i2];
      pos[t * 6 + 5] = _sy[i2];
      col[t * 3] = _col[i0];
      col[t * 3 + 1] = _col[i1];
      col[t * 3 + 2] = _col[i2];
      t++;
    }

    for (var i = 0; i < rows - 1; i++) {
      for (var j = 0; j < seg; j++) {
        final a = i * seg + j, b = i * seg + (j + 1) % seg;
        final c = (i + 1) * seg + (j + 1) % seg, d = (i + 1) * seg + j;
        if (_dz[a] < 0.3 || _dz[b] < 0.3 || _dz[c] < 0.3 || _dz[d] < 0.3) continue;
        // Arkaya bakan dörtgeni at (iki köşe normalinin toplamı kameradan uzaksa).
        final snx = _nx[a] + _nx[c], sny = _ny[a] + _ny[c], snz = _nz[a] + _nz[c];
        if (snx * (_cx - _wx[a]) + sny * (_cy - _wy[a]) + snz * (_cz - _wz[a]) < 0) continue;
        tri(a, b, c);
        tri(a, c, d);
      }
    }
    if (t == 0) return;
    final depth = (mx - _cx) * _sin + (mz - _cz) * _cos - r * 0.5;
    _batches.add(_Batch(pos, col, t, depth, ink));
  }

  // ---------- Çizim ----------

  /// Çizilmeyi bekleyen üçgen sayısı (ölçüm için).
  int get pendingTriangles => _batches.fold(0, (s, b) => s + b.count);

  /// Biriken bütün şekilleri uzaktan yakına tek çağrıda çizer.
  void flush(Canvas canvas) {
    if (_batches.isEmpty) return;
    _batches.sort((a, b) => b.z.compareTo(a.z));
    final total = pendingTriangles;
    final positions = Float32List(total * 6);
    final colors = Int32List(total * 3);
    var t = 0, drawn = 0;
    final paint = Paint();
    void draw() {
      if (t == drawn) return;
      final v = Vertices.raw(VertexMode.triangles,
          Float32List.sublistView(positions, drawn * 6, t * 6),
          colors: Int32List.sublistView(colors, drawn * 3, t * 3));
      canvas.drawVertices(v, BlendMode.dst, paint);
      v.dispose();
      drawn = t;
    }

    for (final bt in _batches) {
      // Mürekkep hattı: şeklin biraz büyük, koyu silüeti; şekil hemen üstüne çizilir,
      // geriye kenarında yumuşak (kenar yumuşatmalı) bir çizgi kalır.
      final ink = bt.ink;
      if (ink != null) {
        draw();
        canvas.drawPath(ink.path(), _inkPaint);
      }
      positions.setRange(t * 6, (t + bt.count) * 6, bt.pos);
      colors.setRange(t * 3, (t + bt.count) * 3, bt.col);
      t += bt.count;
    }
    draw();
    _batches.clear();
  }

  // ---------- Gölgeler ----------

  /// Bir kapsülün yere düşen gölgesini [path]'e ekler (güneş yönünde).
  /// Her gölge aynı yönde dolanan dışbükey bir çokgendir; böylece hepsi tek
  /// bir yolda birleşir, üst üste binenler koyulaşmaz ve tek bulanıklıkla çizilir.
  void addShadow(Path path, Vec3 a, Vec3 b, double r, [double? rb]) {
    final r2 = rb ?? r;
    final gax = a.x - _lx * a.y / _ly, gaz = a.z - _lz * a.y / _ly;
    final gbx = b.x - _lx * b.y / _ly, gbz = b.z - _lz * b.y / _ly;
    var dx = gbx - gax, dz = gbz - gaz;
    final dl = math.sqrt(dx * dx + dz * dz);
    if (dl < 1e-4) {
      dx = 1;
      dz = 0;
    } else {
      dx /= dl;
      dz /= dl;
    }
    final sx = -dz, sz = dx;
    final pts = <Offset>[];
    void arc(double cx, double cz, double rad, double from) {
      for (var i = 0; i <= 5; i++) {
        final t = from + math.pi * i / 5;
        final x = cx + (dx * math.cos(t) + sx * math.sin(t)) * rad;
        final z = cz + (dz * math.cos(t) + sz * math.sin(t)) * rad;
        pts.add(cam.project(Vec3(x, 0.01, z)));
      }
    }

    arc(gbx, gbz, r2, -math.pi / 2);
    arc(gax, gaz, r, math.pi / 2);
    // Dolanma yönünü sabitle (işaretli alan > 0).
    var area = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final p = pts[i], q = pts[(i + 1) % pts.length];
      area += p.dx * q.dy - q.dx * p.dy;
    }
    path.addPolygon(area >= 0 ? pts : pts.reversed.toList(), true);
  }
}

class _Batch {
  final Float32List pos;
  final Int32List col;
  final int count;
  final double z;
  final _Ink? ink;
  _Batch(this.pos, this.col, this.count, this.z, this.ink);
}

/// Ekranda iki daire ve aralarındaki şerit: kapsülün silüeti.
class _Ink {
  final Offset a, b;
  final double ra, rb;
  _Ink(this.a, this.b, this.ra, this.rb);

  Path path() {
    final d = b - a;
    final l = d.distance;
    final p = Path()
      ..addOval(Rect.fromCircle(center: a, radius: ra))
      ..addOval(Rect.fromCircle(center: b, radius: rb));
    if (l > 0.5) {
      final n = Offset(-d.dy / l, d.dx / l);
      final quad = [a + n * ra, b + n * rb, b - n * rb, a - n * ra];
      // Dolanma yönü ovallerle aynı olsun (birleşim boşluk bırakmasın).
      var area = 0.0;
      for (var i = 0; i < 4; i++) {
        final u = quad[i], v = quad[(i + 1) % 4];
        area += u.dx * v.dy - v.dx * u.dy;
      }
      p.addPolygon(area > 0 ? quad : quad.reversed.toList(), true);
    }
    return p;
  }
}

/// Düz renkli yüzey (desen fonksiyonu olarak; mümkünse `color:` kullanın).
Albedo solid(Color c) => (_, _) => c;
