import 'dart:math' as math;
import 'dart:typed_data';

/// İşaretli uzaklık alanından (SDF) üçgen ağı çıkaran "surface nets" yöntemi.
///
/// Alan içeride negatif, dışarıda pozitiftir. Izgaranın işaret değiştiren her
/// hücresine bir köşe konur (kenar kesişimlerinin ortalaması), işaret değiştiren
/// her ızgara kenarı için o kenarı paylaşan dört hücrenin köşeleri bir dörtgen olur.
/// Sonuç tek parça, dikişsiz bir yüzeydir.
class MeshData {
  final Float64List pos; // x,y,z
  final Float64List nrm; // birim normal
  final Int32List tris; // üçgen köşe indisleri
  MeshData(this.pos, this.nrm, this.tris);

  int get vertexCount => pos.length ~/ 3;
  int get triangleCount => tris.length ~/ 3;
}

typedef Field = double Function(double x, double y, double z);

MeshData surfaceNets(Field f, double minX, double minY, double minZ, double maxX, double maxY,
    double maxZ, double cell) {
  final nx = ((maxX - minX) / cell).ceil() + 1;
  final ny = ((maxY - minY) / cell).ceil() + 1;
  final nz = ((maxZ - minZ) / cell).ceil() + 1;
  final vals = Float64List(nx * ny * nz);
  int idx(int i, int j, int k) => (k * ny + j) * nx + i;
  for (var k = 0; k < nz; k++) {
    for (var j = 0; j < ny; j++) {
      for (var i = 0; i < nx; i++) {
        vals[idx(i, j, k)] = f(minX + i * cell, minY + j * cell, minZ + k * cell);
      }
    }
  }

  // Hücre köşeleri.
  final cellVert = Int32List((nx - 1) * (ny - 1) * (nz - 1))..fillRange(0, (nx - 1) * (ny - 1) * (nz - 1), -1);
  int cidx(int i, int j, int k) => (k * (ny - 1) + j) * (nx - 1) + i;
  final pos = <double>[];
  const corners = [
    [0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0], [0, 0, 1], [1, 0, 1], [0, 1, 1], [1, 1, 1],
  ];
  const edges = [
    [0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7],
  ];
  final cv = Float64List(8);
  for (var k = 0; k < nz - 1; k++) {
    for (var j = 0; j < ny - 1; j++) {
      for (var i = 0; i < nx - 1; i++) {
        var mask = 0;
        for (var c = 0; c < 8; c++) {
          final v = vals[idx(i + corners[c][0], j + corners[c][1], k + corners[c][2])];
          cv[c] = v;
          if (v < 0) mask |= 1 << c;
        }
        if (mask == 0 || mask == 255) continue;
        var sx = 0.0, sy = 0.0, sz = 0.0, cnt = 0;
        for (final e in edges) {
          final a = cv[e[0]], b = cv[e[1]];
          if ((a < 0) == (b < 0)) continue;
          final t = a / (a - b);
          final ca = corners[e[0]], cb = corners[e[1]];
          sx += ca[0] + (cb[0] - ca[0]) * t;
          sy += ca[1] + (cb[1] - ca[1]) * t;
          sz += ca[2] + (cb[2] - ca[2]) * t;
          cnt++;
        }
        cellVert[cidx(i, j, k)] = pos.length ~/ 3;
        pos
          ..add(minX + (i + sx / cnt) * cell)
          ..add(minY + (j + sy / cnt) * cell)
          ..add(minZ + (k + sz / cnt) * cell);
      }
    }
  }

  // Dörtgenler: işaret değiştiren her ızgara kenarı için çevresindeki dört hücre.
  final tris = <int>[];
  void quad(int a, int b, int c, int d, bool flip) {
    if (a < 0 || b < 0 || c < 0 || d < 0) return;
    if (flip) {
      tris.addAll([a, c, b, a, d, c]);
    } else {
      tris.addAll([a, b, c, a, c, d]);
    }
  }

  for (var k = 1; k < nz - 1; k++) {
    for (var j = 1; j < ny - 1; j++) {
      for (var i = 0; i < nx - 1; i++) {
        // x yönündeki kenar (i,j,k)-(i+1,j,k)
        final a = vals[idx(i, j, k)], b = vals[idx(i + 1, j, k)];
        if ((a < 0) == (b < 0)) continue;
        quad(cellVert[cidx(i, j - 1, k - 1)], cellVert[cidx(i, j, k - 1)], cellVert[cidx(i, j, k)],
            cellVert[cidx(i, j - 1, k)], a < 0);
      }
    }
  }
  for (var k = 1; k < nz - 1; k++) {
    for (var j = 0; j < ny - 1; j++) {
      for (var i = 1; i < nx - 1; i++) {
        final a = vals[idx(i, j, k)], b = vals[idx(i, j + 1, k)];
        if ((a < 0) == (b < 0)) continue;
        quad(cellVert[cidx(i - 1, j, k - 1)], cellVert[cidx(i - 1, j, k)], cellVert[cidx(i, j, k)],
            cellVert[cidx(i, j, k - 1)], a < 0);
      }
    }
  }
  for (var k = 0; k < nz - 1; k++) {
    for (var j = 1; j < ny - 1; j++) {
      for (var i = 1; i < nx - 1; i++) {
        final a = vals[idx(i, j, k)], b = vals[idx(i, j, k + 1)];
        if ((a < 0) == (b < 0)) continue;
        quad(cellVert[cidx(i - 1, j - 1, k)], cellVert[cidx(i, j - 1, k)], cellVert[cidx(i, j, k)],
            cellVert[cidx(i - 1, j, k)], a < 0);
      }
    }
  }

  // Normaller: alanın eğiminden.
  final n = pos.length ~/ 3;
  final nrm = Float64List(n * 3);
  final h = cell * 0.5;
  for (var v = 0; v < n; v++) {
    final x = pos[v * 3], y = pos[v * 3 + 1], z = pos[v * 3 + 2];
    var gx = f(x + h, y, z) - f(x - h, y, z);
    var gy = f(x, y + h, z) - f(x, y - h, z);
    var gz = f(x, y, z + h) - f(x, y, z - h);
    final l = math.sqrt(gx * gx + gy * gy + gz * gz);
    if (l > 1e-12) {
      gx /= l;
      gy /= l;
      gz /= l;
    }
    nrm[v * 3] = gx;
    nrm[v * 3 + 1] = gy;
    nrm[v * 3 + 2] = gz;
  }
  final out = MeshData(Float64List.fromList(pos), nrm, Int32List.fromList(tris));
  smoothMesh(out, f, cell, iterations: 2);
  return out;
}

/// Yüzeyi yumuşatır: her köşe komşularının ortalamasına doğru çekilir (Laplace),
/// sonra normaller alanın eğiminden yeniden hesaplanır. Pürüzlü ızgara izleri kaybolur.
void smoothMesh(MeshData m, Field f, double cell, {int iterations = 2}) {
  final n = m.vertexCount;
  final nb = List.generate(n, (_) => <int>{});
  for (var t = 0; t < m.tris.length; t += 3) {
    final a = m.tris[t], b = m.tris[t + 1], c = m.tris[t + 2];
    nb[a]..add(b)..add(c);
    nb[b]..add(a)..add(c);
    nb[c]..add(a)..add(b);
  }
  final tmp = Float64List(n * 3);
  for (var it = 0; it < iterations; it++) {
    for (var v = 0; v < n; v++) {
      if (nb[v].isEmpty) {
        for (var k = 0; k < 3; k++) {
          tmp[v * 3 + k] = m.pos[v * 3 + k];
        }
        continue;
      }
      var sx = 0.0, sy = 0.0, sz = 0.0;
      for (final u in nb[v]) {
        sx += m.pos[u * 3];
        sy += m.pos[u * 3 + 1];
        sz += m.pos[u * 3 + 2];
      }
      final c = nb[v].length;
      tmp[v * 3] = m.pos[v * 3] * 0.5 + sx / c * 0.5;
      tmp[v * 3 + 1] = m.pos[v * 3 + 1] * 0.5 + sy / c * 0.5;
      tmp[v * 3 + 2] = m.pos[v * 3 + 2] * 0.5 + sz / c * 0.5;
    }
    m.pos.setAll(0, tmp);
  }
  final h = cell * 0.5;
  for (var v = 0; v < n; v++) {
    final x = m.pos[v * 3], y = m.pos[v * 3 + 1], z = m.pos[v * 3 + 2];
    var gx = f(x + h, y, z) - f(x - h, y, z);
    var gy = f(x, y + h, z) - f(x, y - h, z);
    var gz = f(x, y, z + h) - f(x, y, z - h);
    final l = math.sqrt(gx * gx + gy * gy + gz * gz);
    if (l > 1e-12) {
      gx /= l;
      gy /= l;
      gz /= l;
    }
    m.nrm[v * 3] = gx;
    m.nrm[v * 3 + 1] = gy;
    m.nrm[v * 3 + 2] = gz;
  }
}

// ---------- SDF şekilleri ----------

/// Yuvarlak koni: a'da r1, b'de r2 yarıçaplı, uçları küre (incelen uzuv).
double sdRoundCone(double px, double py, double pz, double ax, double ay, double az, double bx,
    double by, double bz, double r1, double r2) {
  final bax = bx - ax, bay = by - ay, baz = bz - az;
  final pax = px - ax, pay = py - ay, paz = pz - az;
  final l2 = bax * bax + bay * bay + baz * baz;
  final t = l2 < 1e-12 ? 0.0 : ((pax * bax + pay * bay + paz * baz) / l2).clamp(0.0, 1.0);
  final dx = pax - bax * t, dy = pay - bay * t, dz = paz - baz * t;
  return math.sqrt(dx * dx + dy * dy + dz * dz) - (r1 + (r2 - r1) * t);
}

/// Elipsoid (yaklaşık uzaklık).
double sdEllipsoid(double px, double py, double pz, double cx, double cy, double cz, double rx,
    double ry, double rz) {
  final x = (px - cx) / rx, y = (py - cy) / ry, z = (pz - cz) / rz;
  final k0 = math.sqrt(x * x + y * y + z * z);
  final x2 = (px - cx) / (rx * rx), y2 = (py - cy) / (ry * ry), z2 = (pz - cz) / (rz * rz);
  final k1 = math.sqrt(x2 * x2 + y2 * y2 + z2 * z2);
  return k1 < 1e-12 ? -math.min(rx, math.min(ry, rz)) : k0 * (k0 - 1) / k1;
}

/// Yumuşak birleşim (polinom smin): k ne kadar büyükse birleşim o kadar yumuşak.
double smin(double a, double b, double k) {
  final h = (0.5 + 0.5 * (b - a) / k).clamp(0.0, 1.0);
  return b + (a - b) * h - k * h * (1 - h);
}
