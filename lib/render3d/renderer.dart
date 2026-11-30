import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../physics/camera.dart';
import '../physics/vec3.dart';

/// Sahnenin ışığı: güneş + gökyüzü/zemin ortam ışığı.
class Lighting {
  /// Güneşe doğru birim yön (sol önden, yukarıdan).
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
    this.specular = 0.22,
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
/// - Kapsül ve küreleri üçgen ağına çevirir; köşeleri cel ışıkla aydınlatır
///   (gölge / ara ton / aydınlık, renkli kenar ışığı), arkaya bakan yüzleri atar.
/// - **Gruplar:** Bir karakterin bütün parçaları bir gruptur. Önce grubun tek
///   parça dış silüeti mürekkeple çizilir, sonra parçalar üstüne. Böylece
///   karakter tek vücut gibi okunur; parçalar arasında çizgi oluşmaz.
/// - **Keskin renk sınırları:** `cuts` ile verilen yerlerde çift halka konur;
///   şort kenarı, çorap bandı gibi sınırlar bulanmaz.
/// - **Doku:** İstenirse yüzeye resim dokusu (ör. zürafa lekeleri) giydirilir;
///   ışık köşe renginde, desen dokuda (piksel keskinliğinde) olur.
///
/// Hız için köşe başına nesne oluşturulmaz: hesaplar düz sayı dizilerinde yapılır.
class Renderer3D {
  final Camera cam;
  final Lighting light;

  final List<_Batch> _batches = [];
  int _group = -1;
  int _groupSeq = 0;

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
  var _sh = Float64List(0), _tv = Float64List(0), _tu = Float64List(0);
  bool _soft = false;
  var _col = Int32List(0);
  var _hx = Float64List(0), _hy = Float64List(0);
  var _vc = Int32List(0);

  // Şu anki şeklin ekseni (renk örneklemesindeki kaydırma için).
  double _axx = 0, _axy = 0, _axz = 0;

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

  /// Bir karakterin parçalarını toplamaya başla (tek silüet, tek derinlik).
  void beginGroup() => _group = ++_groupSeq;
  void endGroup() => _group = -1;

  static double _ss(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// Mürekkep hattı: iki ucun ekran konumu ve yarıçapı (piksel).
  _Ink? _inkFor(Vec3 a, Vec3 b, double r, double r2, {bool round = true}) {
    final ca = cam.toCamera(a), cb = cam.toCamera(b);
    if (ca.z < 0.3 || cb.z < 0.3) return null;
    final pa = cam.projectCamera(ca), pb = cam.projectCamera(cb);
    final ra = r * _f / ca.z, rb = r2 * _f / cb.z;
    final w = (0.024 * _f / ((ca.z + cb.z) / 2)).clamp(1.0, 2.8);
    return _Ink(pa, pb, ra + w, rb + w, round: round);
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
    _sh = Float64List(_cap);
    _tv = Float64List(_cap);
    _tu = Float64List(_cap);
    _col = Int32List(_cap);
    _hx = Float64List(_cap);
    _hy = Float64List(_cap);
    _vc = Int32List(_cap);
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

  /// Kapsül (a == b ise küre).
  /// - [rb]: b ucundaki yarıçap (incelen uzuv). [flat]: önden arkaya basıklık (dünya z).
  /// - [cuts]: rengin keskin değiştiği yerler (0..1, a'dan b'ye).
  /// - [bands]: boyunca yumuşak renk değişimi için ek eşit aralıklı halka sayısı.
  /// - [texture]: yüzeye giydirilecek desen; [texPerMeter] doku pikseli/metre.
  void capsule(Vec3 a, Vec3 b, double r, Albedo? albedo,
      {Color? color,
      double gloss = 0.3,
      double? rb,
      double flat = 1,
      int bands = 1,
      List<double> cuts = const [],
      bool ink = true,
      Image? texture,
      double texPerMeter = 400,
      double zBias = 0,
      bool caps = true}) {
    final r2 = rb ?? r;
    final mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2, mz = (a.z + b.z) / 2;
    final px = math.max(r, r2) * _ppm(mx, my, mz);
    if (px < 0.5) return;
    // Ekrandaki boyuta göre ayrıntı: küçük parçaya az, büyük parçaya çok üçgen.
    final seg = px < 2.5 ? 6 : (px < 5 ? 8 : (px < 10 ? 12 : (px < 20 ? 16 : 20)));
    final lat = px < 3 ? 1 : (px < 8 ? 2 : (px < 18 ? 3 : 4));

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
    _axx = ax;
    _axy = ay;
    _axz = az;
    // Eksene dik iki birim vektör: p = axis × ref, q = axis × p.
    final rx = ay.abs() < 0.9 ? 0.0 : 1.0, ry = ay.abs() < 0.9 ? 1.0 : 0.0;
    var pxv = -az * ry, pyv = az * rx, pzv = ax * ry - ay * rx;
    final pl = math.sqrt(pxv * pxv + pyv * pyv + pzv * pzv);
    pxv /= pl;
    pyv /= pl;
    pzv /= pl;
    final qx = ay * pzv - az * pyv, qy = az * pxv - ax * pzv, qz = ax * pyv - ay * pxv;

    // Gövde halkaları: eşit aralıklı olanlar + her kesik için çift halka.
    final body = <(double t, double shift)>[];
    if (len > 1e-9) {
      for (var i = 1; i < bands; i++) {
        body.add((i / bands, 0));
      }
      const eps = 0.004;
      for (final c in cuts) {
        if (c <= 0 || c >= 1) continue;
        body.add((c, -eps));
        body.add((c, eps));
      }
      body.sort((p, q) => p.$1 != q.$1 ? p.$1.compareTo(q.$1) : p.$2.compareTo(q.$2));
    }
    final rings = (lat + 1) * 2 + body.length;
    _ensure(rings * seg);
    final (cs, sn) = _circle(seg);
    final slope = len < 1e-6 ? 0.0 : math.atan((r - r2) / len);

    var k = 0;
    void ring(double ccx, double ccy, double ccz, double elev, double rad, bool cap, double shift) {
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
        _sh[k] = shift;
        // Doku için eksen boyunca uzaklık (m).
        _tv[k] = (vx - a.x) * ax + (vy - a.y) * ay + (vz - a.z) * az;
        k++;
      }
    }

    // caps: false → uçları açık halka (kuşak gibi); yalnızca gövde kısmı.
    for (var i = caps ? 0 : lat; i <= lat; i++) {
      ring(a.x, a.y, a.z, -math.pi / 2 + (math.pi / 2 + slope) * i / lat, r, true, 0);
    }
    for (final (t, shift) in body) {
      ring(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t, slope,
          r + (r2 - r) * t, false, shift * len);
    }
    for (var i = 0; i <= (caps ? lat : 0); i++) {
      ring(b.x, b.y, b.z, slope + (math.pi / 2 - slope) * i / lat, r2, true, 0);
    }
    _emit(k ~/ seg, seg, albedo, color, gloss, mx, my, mz, math.max(r, r2),
        ink ? [?_inkFor(a, b, r, r2)] : null,
        texture: texture,
        zBias: zBias,
        texU: 2 * math.pi * (r + r2) / 2 * texPerMeter,
        texV: texPerMeter);
  }

  /// Küre (desenli top gibi).
  void sphere(Vec3 c, double r, Albedo? albedo, {Color? color, double gloss = 0.5, int? segments}) {
    final px = r * _ppm(c.x, c.y, c.z);
    if (px < 0.5) return;
    final seg = segments ?? (px < 4 ? 8 : (px < 12 ? 14 : 18));
    final lat = seg ~/ 2;
    _ensure((lat + 1) * seg);
    final (cs, sn) = _circle(seg);
    _axx = 0;
    _axy = 1;
    _axz = 0;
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
        _sh[k] = 0;
        _tv[k] = 0;
        k++;
      }
    }
    _emit(lat + 1, seg, albedo, color, gloss, c.x, c.y, c.z, r, [?_inkFor(c, c, r, r)]);
  }

  // ---------- Kesitli tüp (gövde, kol, bacak) ----------

  /// Bir iskelet çizgisi boyunca dizilmiş elips kesitlerden pürüzsüz bir yüzey
  /// ("genelleştirilmiş silindir"). Gövde, kol ve bacak gibi kalınlığı boyunca
  /// değişen, insansı biçimler için. Kesitler sırayla verilir; uçlar kapatılır.
  /// [exponent] > 2 kesiti köşeleştirir (göğüs kafesi gibi), 2 = elips.
  void loft(List<LoftSection> s,
      {double gloss = 0.18,
      bool ink = true,
      double exponent = 2,
      bool capStart = true,
      bool capEnd = true,
      double zBias = 0}) {
    if (s.length < 2) return;
    var maxW = 0.0;
    var mx = 0.0, my = 0.0, mz = 0.0;
    for (final q in s) {
      maxW = math.max(maxW, math.max(q.w, q.d));
      mx += q.c.x;
      my += q.c.y;
      mz += q.c.z;
    }
    mx /= s.length;
    my /= s.length;
    mz /= s.length;
    final px = maxW * _ppm(mx, my, mz);
    if (px < 0.5) return;
    final seg = px < 3 ? 8 : (px < 8 ? 12 : (px < 18 ? 16 : 22));
    final (cs, sn) = _circle(seg);
    final e = 2 / exponent;

    // Halkalar: [başlangıç kutbu] + kesitler + [bitiş kutbu].
    final rows = s.length + (capStart ? 1 : 0) + (capEnd ? 1 : 0);
    _ensure(rows * seg);
    var k = 0;
    void pole(LoftSection q, LoftSection toward, double sign) {
      // Kesitin biraz dışında tek nokta: ucu yuvarlak kapatır.
      final axis = (q.c - toward.c).normalized;
      final p = q.c + axis * (math.min(q.w, q.d) * 0.55);
      for (var j = 0; j < seg; j++) {
        _wx[k] = p.x;
        _wy[k] = p.y;
        _wz[k] = p.z;
        _vc[k] = q.color.toARGB32();
        k++;
      }
    }

    if (capStart) pole(s.first, s[1], -1);
    for (final q in s) {
      final side = q.sideColor?.toARGB32() ?? q.color.toARGB32();
      final main = q.color.toARGB32();
      for (var j = 0; j < seg; j++) {
        final c = cs[j], sv = sn[j];
        // Süper elips: |x|^n + |y|^n = 1
        final xs = c.sign * math.pow(c.abs(), e).toDouble();
        final ys = sv.sign * math.pow(sv.abs(), e).toDouble();
        final p = q.c + q.side * (q.w * xs) + q.front * (q.d * ys);
        _wx[k] = p.x;
        _wy[k] = p.y;
        _wz[k] = p.z;
        _vc[k] = c.abs() > 0.88 ? side : main;
        k++;
      }
    }
    if (capEnd) pole(s.last, s[s.length - 2], 1);

    // Normaller: komşu noktalardan (çevre yönü × boy yönü), dışarı bakacak biçimde.
    for (var i = 0; i < rows; i++) {
      final ip = math.max(0, i - 1), inn = math.min(rows - 1, i + 1);
      // Bu satırın merkezi (dışarı yönünü belirlemek için).
      var cx = 0.0, cy = 0.0, cz = 0.0;
      for (var j = 0; j < seg; j++) {
        cx += _wx[i * seg + j];
        cy += _wy[i * seg + j];
        cz += _wz[i * seg + j];
      }
      cx /= seg;
      cy /= seg;
      cz /= seg;
      for (var j = 0; j < seg; j++) {
        final a = i * seg + (j + 1) % seg, b = i * seg + (j - 1 + seg) % seg;
        final u = inn * seg + j, d = ip * seg + j;
        final tx = _wx[a] - _wx[b], ty = _wy[a] - _wy[b], tz = _wz[a] - _wz[b];
        final lx = _wx[u] - _wx[d], ly = _wy[u] - _wy[d], lz = _wz[u] - _wz[d];
        var nx = ty * lz - tz * ly, ny = tz * lx - tx * lz, nz = tx * ly - ty * lx;
        var nl = math.sqrt(nx * nx + ny * ny + nz * nz);
        final i0 = i * seg + j;
        if (nl < 1e-9) {
          // Kutup noktası: tüpün ekseni yönünde.
          nx = _wx[i0] - _wx[(i == 0 ? 1 : rows - 2) * seg + j];
          ny = _wy[i0] - _wy[(i == 0 ? 1 : rows - 2) * seg + j];
          nz = _wz[i0] - _wz[(i == 0 ? 1 : rows - 2) * seg + j];
          nl = math.sqrt(nx * nx + ny * ny + nz * nz);
          if (nl < 1e-9) nl = 1;
        }
        nx /= nl;
        ny /= nl;
        nz /= nl;
        // Dışarı baksın.
        if (nx * (_wx[i0] - cx) + ny * (_wy[i0] - cy) + nz * (_wz[i0] - cz) < 0) {
          nx = -nx;
          ny = -ny;
          nz = -nz;
        }
        _nx[i0] = nx;
        _ny[i0] = ny;
        _nz[i0] = nz;
        _sh[i0] = 0;
        _tv[i0] = 0;
      }
    }
    // Mürekkep: ardışık kesitler arasında kapsül silüetleri.
    List<_Ink>? inks;
    if (ink) {
      inks = [];
      for (var i = 0; i < s.length - 1; i++) {
        // Yalnızca kenarları izleyen dörtgen (yuvarlak uç yok: gövdeden taşmasın).
        final a = _inkFor(s[i].c, s[i + 1].c, s[i].w, s[i + 1].w, round: false);
        if (a != null) inks.add(a);
      }
      // Uçlarda küçük yuvarlaklar (kapalı uçlar için).
      for (final q in [if (capStart) s.first, if (capEnd) s.last]) {
        final m = math.min(q.w, q.d) * 0.8;
        final c = _inkFor(q.c, q.c, m, m);
        if (c != null) inks.add(c);
      }
    }
    _emit(rows, seg, null, null, gloss, mx, my, mz, maxW, inks, vertexColored: true, zBias: zBias);
  }

  /// Köşeleri aydınlat, izdüşür; görünen dörtgenleri bir parça olarak sakla.
  void _emit(int rows, int seg, Albedo? albedo, Color? color, double gloss, double mx, double my,
      double mz, double r, List<_Ink>? ink,
      {Image? texture,
      double texU = 1,
      double texV = 1,
      double zBias = 0,
      bool vertexColored = false,
      Int32List? meshTris}) {
    final n = rows * seg;
    final shin = 8 + 30 * gloss, specK = gloss * light.specular;
    // Dokulu yüzeyde renk dokudan gelir; köşe rengi yalnızca ışık (ve ton).
    final white = texture != null && color == null && albedo == null;
    final cr = white ? 1.0 : (color?.r ?? 0), cg = white ? 1.0 : (color?.g ?? 0);
    final cb = white ? 1.0 : (color?.b ?? 0);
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
      if (vertexColored) {
        final v = _vc[i];
        ar = ((v >> 16) & 255) / 255;
        ag = ((v >> 8) & 255) / 255;
        ab = (v & 255) / 255;
      } else if (albedo == null) {
        ar = cr;
        ag = cg;
        ab = cb;
      } else {
        final s = _sh[i];
        final c = albedo(Vec3(nx, ny, nz), Vec3(x + _axx * s, y + _axy * s, z + _axz * s));
        ar = c.r;
        ag = c.g;
        ab = c.b;
      }
      // Cel ışık: gölge, ara ton ve aydınlık arasında keskin geçişler.
      final hemi = ny * 0.5 + 0.5;
      final ao = 0.72 + 0.28 * (y / 0.45).clamp(0.0, 1.0);
      final lam = nx * _lx + ny * _ly + nz * _lz;
      final diff = _soft
          ? 0.55 * _ss(-0.25, 0.3, lam) + 0.45 * _ss(0.25, 0.7, lam)
          : 0.5 * _ss(-0.05, 0.08, lam) + 0.5 * _ss(0.42, 0.55, lam);
      var vx = -dx, vy = -dy, vz = -dzw;
      final vl = math.sqrt(vx * vx + vy * vy + vz * vz);
      vx /= vl;
      vy /= vl;
      vz /= vl;
      final hx = _lx + vx, hy = _ly + vy, hz = _lz + vz;
      final hl = math.sqrt(hx * hx + hy * hy + hz * hz);
      final nh = math.max(0.0, (nx * hx + ny * hy + nz * hz) / hl);
      // Kumaş gibi yumuşak, geniş parlama (plastik çizgi değil).
      final spec = specK * _ss(0.35, 0.75, math.pow(nh, shin).toDouble());
      final double edge = 1 - math.max(0.0, nx * vx + ny * vy + nz * vz);
      final rim = _ss(0.55, 0.72, edge) * (0.42 - 0.25 * diff);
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

    // Şişirilmiş kabuk (mürekkep): her köşe, yüzey yönünün ekrandaki izdüşümü boyunca
    // birkaç piksel dışarı itilir. Bu kabuk modelin arkasına koyu çizilince kontur
    // vücudun her eğrisini birebir izler (dörtgen/daire yamaları yok).
    final hullOn = ink != null;
    if (hullOn) {
      final cd = (mx - _cx) * _sin + (mz - _cz) * _cos;
      final w = (0.024 * _f / (cd < 0.3 ? 0.3 : cd)).clamp(1.0, 2.6);
      for (var i = 0; i < n; i++) {
        if (_dz[i] < 0.3) continue;
        final qx = _wx[i] + _nx[i] * 0.03, qy = _wy[i] + _ny[i] * 0.03, qz = _wz[i] + _nz[i] * 0.03;
        final dx = qx - _cx, dzw = qz - _cz;
        final cz = dx * _sin + dzw * _cos;
        if (cz < 0.3) {
          _hx[i] = _sx[i];
          _hy[i] = _sy[i];
          continue;
        }
        final sx = _w2 + _f * (dx * _cos - dzw * _sin) / cz, sy = _py - _f * (qy - _cy) / cz;
        var ex = sx - _sx[i], ey = sy - _sy[i];
        final el = math.sqrt(ex * ex + ey * ey);
        if (el > 1e-6) {
          ex = ex / el * w;
          ey = ey / el * w;
        } else {
          ex = 0;
          ey = 0;
        }
        _hx[i] = _sx[i] + ex;
        _hy[i] = _sy[i] + ey;
      }
    }

    // Görünen dörtgenler → üçgenler.
    final maxTris = meshTris != null ? meshTris.length ~/ 3 : (rows - 1) * seg * 2;
    final hull = hullOn ? Float32List(maxTris * 6) : null;
    final pos = Float32List(maxTris * 6);
    final col = Int32List(maxTris * 3);
    final uv = texture != null ? Float32List(maxTris * 6) : null;
    var t = 0;
    void tri(int i0, int i1, int i2, double u0, double u1, double u2) {
      pos[t * 6] = _sx[i0];
      pos[t * 6 + 1] = _sy[i0];
      pos[t * 6 + 2] = _sx[i1];
      pos[t * 6 + 3] = _sy[i1];
      pos[t * 6 + 4] = _sx[i2];
      pos[t * 6 + 5] = _sy[i2];
      col[t * 3] = _col[i0];
      col[t * 3 + 1] = _col[i1];
      col[t * 3 + 2] = _col[i2];
      if (hull != null) {
        hull[t * 6] = _hx[i0];
        hull[t * 6 + 1] = _hy[i0];
        hull[t * 6 + 2] = _hx[i1];
        hull[t * 6 + 3] = _hy[i1];
        hull[t * 6 + 4] = _hx[i2];
        hull[t * 6 + 5] = _hy[i2];
      }
      if (uv != null) {
        uv[t * 6] = u0 * texU;
        uv[t * 6 + 1] = _tv[i0] * texV;
        uv[t * 6 + 2] = u1 * texU;
        uv[t * 6 + 3] = _tv[i1] * texV;
        uv[t * 6 + 4] = u2 * texU;
        uv[t * 6 + 5] = _tv[i2] * texV;
      }
      t++;
    }

    if (meshTris != null) {
      // Tek parça ağ: görünen üçgenler kendi içinde uzaktan yakına sıralanır
      // (kol gövdenin önündeyse doğru görünsün).
      final vis = <int>[];
      final dep = <double>[];
      for (var q = 0; q < meshTris.length; q += 3) {
        final a = meshTris[q], b = meshTris[q + 1], c = meshTris[q + 2];
        if (_dz[a] < 0.3 || _dz[b] < 0.3 || _dz[c] < 0.3) continue;
        // Ekranda dolanma yönüyle arka yüzü at.
        final cross = (_sx[b] - _sx[a]) * (_sy[c] - _sy[a]) - (_sy[b] - _sy[a]) * (_sx[c] - _sx[a]);
        if (cross >= 0) continue;
        vis.add(q);
        dep.add(_dz[a] + _dz[b] + _dz[c]);
      }
      final order = List<int>.generate(vis.length, (i) => i)..sort((x, y) => dep[y].compareTo(dep[x]));
      for (final o in order) {
        final q = vis[o];
        final a = meshTris[q], b = meshTris[q + 1], c = meshTris[q + 2];
        // Köşeleri farklı palet sütunlarındaki üçgen: hepsi ilk köşenin sütununu kullanır
        // (aradaki sütunun rengi dikişte görünmesin).
        final u = _tu[a];
        if ((_tu[b] - u).abs() > 1 || (_tu[c] - u).abs() > 1) {
          // Sütunlar arası dikiş üçgeni: düz, ilk köşenin rengi.
          final v0 = _tv[b], v1 = _tv[c];
          _tv[b] = _tv[a];
          _tv[c] = _tv[a];
          tri(a, b, c, u, u, u);
          _tv[b] = v0;
          _tv[c] = v1;
        } else {
          tri(a, b, c, u, _tu[b], _tu[c]);
        }
      }
    }
    for (var i = 0; meshTris == null && i < rows - 1; i++) {
      for (var j = 0; j < seg; j++) {
        final a = i * seg + j, b = i * seg + (j + 1) % seg;
        final c = (i + 1) * seg + (j + 1) % seg, d = (i + 1) * seg + j;
        if (_dz[a] < 0.3 || _dz[b] < 0.3 || _dz[c] < 0.3 || _dz[d] < 0.3) continue;
        // Arkaya bakan dörtgeni at.
        final snx = _nx[a] + _nx[c], sny = _ny[a] + _ny[c], snz = _nz[a] + _nz[c];
        if (snx * (_cx - _wx[a]) + sny * (_cy - _wy[a]) + snz * (_cz - _wz[a]) < 0) continue;
        final u0 = j / seg, u1 = (j + 1) / seg;
        tri(a, b, c, u0, u1, u1);
        tri(a, c, d, u0, u1, u0);
      }
    }
    if (t == 0) return;
    final depth = (mx - _cx) * _sin + (mz - _cz) * _cos - r * 0.5 - zBias;
    final group = _group >= 0 ? _group : ++_groupSeq;
    _batches.add(_Batch(pos, col, uv, texture, t, depth, null, group, hull,
        crisp: meshTris != null, zGroup: depth + zBias));
  }

  /// Tek parça, derili (iskelete bağlı) ağ: köşe konumu, normal ve rengi verilir.
  /// [palette] verilirse renk köşeden değil dokudan okunur ([uv]: köşe başına u,v piksel);
  /// renk sınırları piksel keskinliğinde olur.
  void mesh(Float64List pos, Float64List nrm, Int32List colors, Int32List tris,
      {double gloss = 0.18, bool ink = true, double zBias = 0, Image? palette, Float64List? uv}) {
    final n = pos.length ~/ 3;
    if (n == 0) return;
    _ensure(n);
    var mx = 0.0, my = 0.0, mz = 0.0, minY = 1e9, maxY = -1e9;
    for (var i = 0; i < n; i++) {
      _wx[i] = pos[i * 3];
      _wy[i] = pos[i * 3 + 1];
      _wz[i] = pos[i * 3 + 2];
      _nx[i] = nrm[i * 3];
      _ny[i] = nrm[i * 3 + 1];
      _nz[i] = nrm[i * 3 + 2];
      _vc[i] = palette != null ? 0xFFFFFFFF : colors[i];
      _sh[i] = 0;
      _tu[i] = uv != null ? uv[i * 2] : 0;
      _tv[i] = uv != null ? uv[i * 2 + 1] : 0;
      mx += _wx[i];
      my += _wy[i];
      mz += _wz[i];
      minY = math.min(minY, _wy[i]);
      maxY = math.max(maxY, _wy[i]);
    }
    mx /= n;
    my /= n;
    mz /= n;
    _soft = true;
    _emit(n, 1, null, null, gloss, mx, my, mz, 0.3, ink ? const <_Ink>[] : null,
        vertexColored: true, meshTris: tris, zBias: zBias, texture: palette);
    _soft = false;
  }

  // ---------- Çizim ----------

  /// Çizilmeyi bekleyen üçgen sayısı (ölçüm için).
  int get pendingTriangles => _batches.fold(0, (s, b) => s + b.count);

  /// Biriken bütün şekilleri çizer: gruplar uzaktan yakına; her grupta önce
  /// tek parça mürekkep silüeti, sonra parçalar (uzaktan yakına).
  void flush(Canvas canvas) {
    if (_batches.isEmpty) return;
    final groups = <int, List<_Batch>>{};
    for (final b in _batches) {
      (groups[b.group] ??= []).add(b);
    }
    // Grubun derinliği: parçalarının en yakın gerçek derinliği değil, ortalaması (zBias hariç).
    double depthOf(List<_Batch> g) => g.fold(0.0, (s, b) => s + b.zGroup) / g.length;
    final order = groups.values.toList()..sort((a, b) => depthOf(b).compareTo(depthOf(a)));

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

    for (final g in order) {
      // Grubun bütün şişirilmiş kabukları tek seferde koyu çizilir (tek parça kontur).
      final hulls = [for (final b in g) if (b.hull != null) b];
      if (hulls.isNotEmpty) {
        draw();
        final n = hulls.fold(0, (s, b) => s + b.count);
        final hp = Float32List(n * 6);
        var o = 0;
        for (final b in hulls) {
          hp.setRange(o * 6, (o + b.count) * 6, b.hull!);
          o += b.count;
        }
        final v = Vertices.raw(VertexMode.triangles, hp);
        canvas.drawVertices(v, BlendMode.srcOver, _inkPaint);
        v.dispose();
      }
      g.sort((a, b) => b.z.compareTo(a.z));
      for (final b in g) {
        if (b.texture != null) {
          draw();
          final v = Vertices.raw(VertexMode.triangles, Float32List.sublistView(b.pos, 0, b.count * 6),
              textureCoordinates: Float32List.sublistView(b.uv!, 0, b.count * 6),
              colors: Int32List.sublistView(b.col, 0, b.count * 3));
          canvas.drawVertices(
              v,
              BlendMode.modulate,
              Paint()
                ..shader = ImageShader(b.texture!, TileMode.repeated, TileMode.repeated,
                    Float64List.fromList(const [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
                    filterQuality: b.crisp ? FilterQuality.none : FilterQuality.medium));
          v.dispose();
          continue;
        }
        positions.setRange(t * 6, (t + b.count) * 6, b.pos);
        colors.setRange(t * 3, (t + b.count) * 3, b.col);
        t += b.count;
      }
      draw();
    }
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
  final Float32List? uv;
  final Image? texture;
  final int count;
  final double z;
  final List<_Ink>? ink;
  final int group;
  final Float32List? hull;

  /// Palet dokusu: en yakın piksel (renk sınırları keskin).
  final bool crisp;

  /// Karakterler arası sıralama için gerçek derinlik (zBias hariç: zBias yalnızca
  /// bir karakterin kendi parçaları arasındaki sırayı değiştirir).
  final double zGroup;
  _Batch(this.pos, this.col, this.uv, this.texture, this.count, this.z, this.ink, this.group, this.hull,
      {this.crisp = false, required this.zGroup});
}

/// Ekranda iki daire ve aralarındaki şerit: kapsülün silüeti.
class _Ink {
  final Offset a, b;
  final double ra, rb;

  /// false: yalnızca kenar dörtgeni (kesitli tüp parçaları için).
  final bool round;
  _Ink(this.a, this.b, this.ra, this.rb, {this.round = true});

  /// Silüeti yola ekler. Hepsi aynı yönde dolanır; birleşim boşluk bırakmaz.
  void addTo(Path p) {
    final d = b - a;
    final l = d.distance;
    final pts = <Offset>[];
    if (!round) {
      if (l < 0.5) return;
      final n = Offset(-d.dy / l, d.dx / l);
      pts.addAll([a + n * ra, b + n * rb, b - n * rb, a - n * ra]);
    } else if (l < 0.5) {
      final r = math.max(ra, rb);
      for (var i = 0; i < 20; i++) {
        final t = i / 20 * 2 * math.pi;
        pts.add(a + Offset(math.cos(t), math.sin(t)) * r);
      }
    } else {
      // b çevresinde yarım daire, a çevresinde öteki yarım daire (dışbükey kapsül).
      final ang = math.atan2(d.dy, d.dx);
      for (var i = 0; i <= 10; i++) {
        final t = ang - math.pi / 2 + math.pi * i / 10;
        pts.add(b + Offset(math.cos(t), math.sin(t)) * rb);
      }
      for (var i = 0; i <= 10; i++) {
        final t = ang + math.pi / 2 + math.pi * i / 10;
        pts.add(a + Offset(math.cos(t), math.sin(t)) * ra);
      }
    }
    var area = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final u = pts[i], v = pts[(i + 1) % pts.length];
      area += u.dx * v.dy - v.dx * u.dy;
    }
    p.addPolygon(area >= 0 ? pts : pts.reversed.toList(), true);
  }
}

/// Düz renkli yüzey (desen fonksiyonu olarak; mümkünse `color:` kullanın).
Albedo solid(Color c) => (_, _) => c;

/// Kesitli tüpün bir kesiti: merkez, yan ve ön eksenleri (birim), yarı genişlik
/// ve yarı derinlik, renk (yanlarda istenirse ayrı renk: forma yan paneli gibi).
class LoftSection {
  final Vec3 c, side, front;
  final double w, d;
  final Color color;
  final Color? sideColor;
  const LoftSection(this.c, this.side, this.front, this.w, this.d, this.color, [this.sideColor]);
}
