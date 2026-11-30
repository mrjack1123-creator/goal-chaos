import 'dart:math' as math;
import 'dart:typed_data';

import '../physics/body.dart';
import '../physics/vec3.dart';
import '../render3d/sdf.dart';

/// Tek parça, dikişsiz insan vücudu ve iskelete bağlı derisi.
///
/// Açılışta bir kez: dinlenme duruşundaki (kollar hafif açık) iskeletten anatomik
/// şekiller (göğüs, bel, kalça, kürek, trapez, omuz kası, boyun, baş, uzuvlar)
/// yumuşak birleşimle tek bir alana kaynaştırılır, "surface nets" ile ağ çıkarılır.
/// Her köşe en yakın iki kemiğe ağırlıkla bağlanır (doğrusal karışımlı deri).
/// Her karede kemiklerin yeni duruşuna göre deri bükülür.
class BodyMesh {
  final MeshData mesh;

  /// Köşe başına: iki kemik, ağırlık, kemiklerin dinlenme çerçevesindeki yerel konum ve normal.
  final Int32List boneA, boneB;
  final Float64List weightA;
  final Float64List localA, localB, nLocalA, nLocalB;

  /// Köşe başına bölge (renk için) ve kemik boyunca konum (0..1).
  final Int8List region;
  final Float64List along;

  /// Köşenin dinlenme duruşundaki leğene göre yüksekliği (forma/şort sınırı için).
  final Float64List restY;

  final Float64List outPos, outNrm;

  BodyMesh._(this.mesh, this.boneA, this.boneB, this.weightA, this.localA, this.localB, this.nLocalA,
      this.nLocalB, this.region, this.along, this.restY)
      : outPos = Float64List(mesh.pos.length),
        outNrm = Float64List(mesh.pos.length);

  static BodyMesh? _high, _low, _far;

  /// Yakın karakterler (şutçu) için sık, uzaktakiler için seyrek ağ.
  static BodyMesh get high => _high ??= BodyMesh._build(0.021);
  static BodyMesh get low => _low ??= BodyMesh._build(0.034);

  /// Uzaktaki (ekranda küçük: baraj, kaleci) karakterler için en seyrek ağ.
  static BodyMesh get far => _far ??= BodyMesh._build(0.046);

  /// Ağları yükleme sırasında hazırlar (ilk karede donma olmasın).
  static void warmUp() {
    _high ??= BodyMesh._build(0.021);
    _low ??= BodyMesh._build(0.034);
    _far ??= BodyMesh._build(0.046);
  }

  /// Dinlenme duruşu: dik, kollar 25° açık, avuçlar içe.
  static List<Bone> restBones() => buildHuman(const HumanPose(
        pelvis: Vec3(0, 0.96, 0),
        handL: Vec3(-0.47, 0.9, -0.02),
        handR: Vec3(0.47, 0.9, -0.02),
      ));

  static BodyMesh _build(double cell) {
    final b = restBones();
    final p = b[16].a.lerp(b[16].b, 0.5); // leğen ortası
    final py = p.y;
    Vec3 j(int i, [bool end = false]) => end ? b[i].b : b[i].a;

    // Anatomik şekiller. Yüz −z yönüne bakar.
    double field(double x, double y, double z) {
      // Gövde: göğüs kafesi, bel, kalça; arkada kürek kemikleri; üstte trapez.
      var d = sdEllipsoid(x, y, z, 0, py + 0.33, 0.005, 0.168, 0.17, 0.112);
      d = smin(d, sdEllipsoid(x, y, z, 0, py + 0.17, 0.0, 0.142, 0.13, 0.1), 0.06);
      d = smin(d, sdEllipsoid(x, y, z, 0, py + 0.0, 0.008, 0.165, 0.125, 0.112), 0.06);
      // Kalça arkası (kaba etler) ve göğüs önü.
      d = smin(d, sdEllipsoid(x, y, z, -0.07, py - 0.03, 0.05, 0.085, 0.1, 0.075), 0.04);
      d = smin(d, sdEllipsoid(x, y, z, 0.07, py - 0.03, 0.05, 0.085, 0.1, 0.075), 0.04);
      d = smin(d, sdEllipsoid(x, y, z, -0.075, py + 0.36, -0.06, 0.08, 0.07, 0.06), 0.04);
      d = smin(d, sdEllipsoid(x, y, z, 0.075, py + 0.36, -0.06, 0.08, 0.07, 0.06), 0.04);
      // Trapez: boyundan omuzlara inen yumuşak eğim.
      for (final s in const [-1.0, 1.0]) {
        d = smin(d, sdRoundCone(x, y, z, 0, py + 0.5, 0.01, s * 0.17, py + 0.445, 0.01, 0.055, 0.05), 0.05);
        // Omuz kası (deltoid).
        final sh = j(s < 0 ? 3 : 6);
        d = smin(d, sdEllipsoid(x, y, z, sh.x + s * 0.012, sh.y - 0.02, sh.z, 0.068, 0.085, 0.07), 0.035);
      }
      // Boyun (baş ayrı çizilir: saç ve yüz ayrıntıları ona göre sıralanır).
      d = smin(d, sdRoundCone(x, y, z, 0, py + 0.46, 0.012, 0, py + 0.64, 0.006, 0.06, 0.05), 0.035);
      // Kollar: üst kol (pazu), ön kol, el.
      for (final (ua, fa, _) in const [(3, 4, 5), (6, 7, 8)]) {
        final s = j(ua), e = j(ua, true), h = j(fa, true);
        d = smin(d, sdRoundCone(x, y, z, s.x, s.y, s.z, e.x, e.y, e.z, 0.058, 0.043), 0.03);
        d = smin(d, sdRoundCone(x, y, z, e.x, e.y, e.z, h.x, h.y, h.z, 0.045, 0.031), 0.02);
        final dir = (h - e).normalized;
        final hm = h + dir * 0.045;
        d = smin(d, sdEllipsoid(x, y, z, hm.x, hm.y, hm.z, 0.03, 0.05, 0.022), 0.02);
      }
      // Bacaklar: uyluk, diz, baldır, bilek, krampon.
      for (final (th, sh, ft) in const [(9, 10, 11), (12, 13, 14)]) {
        final hp = j(th), kn = j(th, true), an = j(sh, true);
        d = smin(d, sdRoundCone(x, y, z, hp.x, hp.y + 0.03, hp.z, kn.x, kn.y, kn.z, 0.098, 0.058), 0.045);
        final calf = kn.lerp(an, 0.33) + const Vec3(0, 0, 0.018);
        d = smin(d, sdRoundCone(x, y, z, kn.x, kn.y, kn.z, calf.x, calf.y, calf.z, 0.056, 0.062), 0.03);
        d = smin(d, sdRoundCone(x, y, z, calf.x, calf.y, calf.z, an.x, an.y, an.z, 0.062, 0.035), 0.03);
        final toe = j(ft, true);
        final heel = an + const Vec3(0, -0.06, 0.035);
        d = smin(d, sdRoundCone(x, y, z, heel.x, heel.y, heel.z, toe.x, toe.y - 0.005, toe.z, 0.048, 0.04), 0.025);
      }
      return d;
    }

    final m = surfaceNets(field, -0.62, 0.0, -0.3, 0.62, 1.92, 0.3, cell);
    final n = m.vertexCount;

    // Deri: kemikler (kozmetikler hariç) ve dinlenme çerçeveleri.
    final skel = [for (var i = 0; i < 17; i++) i];
    final frames = _frames(b);
    final boneA = Int32List(n), boneB = Int32List(n);
    final wA = Float64List(n);
    final la = Float64List(n * 3), lb = Float64List(n * 3), na = Float64List(n * 3), nb = Float64List(n * 3);
    final region = Int8List(n);
    final along = Float64List(n);
    final restY = Float64List(n);
    for (var v = 0; v < n; v++) {
      final pv = Vec3(m.pos[v * 3], m.pos[v * 3 + 1], m.pos[v * 3 + 2]);
      var best = -1, second = -1;
      var d1 = 1e9, d2 = 1e9;
      var t1 = 0.0;
      for (final i in skel) {
        final (dd, t) = _distToBone(pv, b[i]);
        // Gövde çubukları (omuz/kalça) yalnızca gövde içinde etkili olsun.
        final d = dd + (i == 15 || i == 16 ? 0.03 : 0);
        if (d < d1) {
          d2 = d1;
          second = best;
          d1 = d;
          best = i;
          t1 = t;
        } else if (d < d2) {
          d2 = d;
          second = i;
        }
      }
      // Ağırlık: yakın kemik baskın, eklem yerlerinde yumuşak geçiş.
      final w1 = 1 / math.pow(d1 + 0.012, 4), w2 = 1 / math.pow(d2 + 0.012, 4);
      boneA[v] = best;
      boneB[v] = second;
      wA[v] = w1 / (w1 + w2);
      region[v] = best;
      along[v] = t1;
      restY[v] = pv.y - py;
      final nv = Vec3(m.nrm[v * 3], m.nrm[v * 3 + 1], m.nrm[v * 3 + 2]);
      void store(Float64List lp, Float64List ln, int bi) {
        final f = frames[bi];
        final q = pv - f.o;
        lp[v * 3] = q.dot(f.x);
        lp[v * 3 + 1] = q.dot(f.y);
        lp[v * 3 + 2] = q.dot(f.z);
        ln[v * 3] = nv.dot(f.x);
        ln[v * 3 + 1] = nv.dot(f.y);
        ln[v * 3 + 2] = nv.dot(f.z);
      }

      store(la, na, best);
      store(lb, nb, second);
    }
    return BodyMesh._(m, boneA, boneB, wA, la, lb, na, nb, region, along, restY);
  }

  /// Kemiklerin duruşuna göre deriyi büker ([outPos], [outNrm] dolar).
  void skin(List<Bone> bones) {
    final f = _frames(bones);
    final n = mesh.vertexCount;
    for (var v = 0; v < n; v++) {
      final fa = f[boneA[v]], fb = f[boneB[v]];
      final w = weightA[v], u = 1 - w;
      final i = v * 3;
      final ax = localA[i], ay = localA[i + 1], az = localA[i + 2];
      final bx = localB[i], by = localB[i + 1], bz = localB[i + 2];
      outPos[i] = w * (fa.o.x + fa.x.x * ax + fa.y.x * ay + fa.z.x * az) +
          u * (fb.o.x + fb.x.x * bx + fb.y.x * by + fb.z.x * bz);
      outPos[i + 1] = w * (fa.o.y + fa.x.y * ax + fa.y.y * ay + fa.z.y * az) +
          u * (fb.o.y + fb.x.y * bx + fb.y.y * by + fb.z.y * bz);
      outPos[i + 2] = w * (fa.o.z + fa.x.z * ax + fa.y.z * ay + fa.z.z * az) +
          u * (fb.o.z + fb.x.z * bx + fb.y.z * by + fb.z.z * bz);
      final nax = nLocalA[i], nay = nLocalA[i + 1], naz = nLocalA[i + 2];
      final nbx = nLocalB[i], nby = nLocalB[i + 1], nbz = nLocalB[i + 2];
      var nx = w * (fa.x.x * nax + fa.y.x * nay + fa.z.x * naz) + u * (fb.x.x * nbx + fb.y.x * nby + fb.z.x * nbz);
      var ny = w * (fa.x.y * nax + fa.y.y * nay + fa.z.y * naz) + u * (fb.x.y * nbx + fb.y.y * nby + fb.z.y * nbz);
      var nz = w * (fa.x.z * nax + fa.y.z * nay + fa.z.z * naz) + u * (fb.x.z * nbx + fb.y.z * nby + fb.z.z * nbz);
      final l = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (l > 1e-9) {
        nx /= l;
        ny /= l;
        nz /= l;
      }
      outNrm[i] = nx;
      outNrm[i + 1] = ny;
      outNrm[i + 2] = nz;
    }
  }

  static (double, double) _distToBone(Vec3 p, Bone b) {
    final ab = b.b - b.a;
    final l2 = ab.lengthSquared;
    final t = l2 < 1e-12 ? 0.0 : ((p - b.a).dot(ab) / l2).clamp(0.0, 1.0);
    final q = b.a + ab * t;
    return ((p - q).length - b.radiusAt(t) * 0.6, t);
  }

  /// Her kemik için çerçeve: başlangıç noktası ve üç eksen.
  /// x: kemik yönü, y: vücudun yüz yönüne en yakın dik, z: x × y.
  static List<_Frame> _frames(List<Bone> b) {
    final up = (b[0].b - b[0].a).normalized;
    final side = (b[16].b - b[16].a).normalized;
    final face = up.cross(side).normalized;
    _Frame make(Vec3 o, Vec3 axis, Vec3 ref) {
      var x = axis.normalized;
      if (x.length < 1e-9) x = up;
      var y = ref - x * ref.dot(x);
      if (y.length < 1e-6) {
        y = side - x * side.dot(x);
      }
      y = y.normalized;
      return _Frame(o, x, y, x.cross(y));
    }

    final out = <_Frame>[];
    for (var i = 0; i < 17; i++) {
      final bone = b[i];
      var axis = bone.b - bone.a;
      if (axis.length < 1e-6) {
        // Nokta kemikler: el → ön kol yönü, baş → gövde yönü.
        axis = switch (i) {
          5 => b[4].b - b[4].a,
          8 => b[7].b - b[7].a,
          _ => up,
        };
      }
      final ref = (i == 15 || i == 16) ? up : face;
      out.add(make(bone.a, axis, ref));
    }
    return out;
  }
}

class _Frame {
  final Vec3 o, x, y, z;
  _Frame(this.o, this.x, this.y, this.z);
}
