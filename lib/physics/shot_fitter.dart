import 'dart:math' as math;
import 'dart:ui';

import 'ball.dart';
import 'camera.dart';
import 'free_kick.dart';
import 'vec3.dart';

/// Oyuncunun çizdiği eğriyi bir vuruşa çevirir.
///
/// Çizgi şöyle okunur:
/// - **Bittiği yer** → kale çizgisi düzleminde hedef nokta.
/// - **Ne kadar ve hangi yöne büküldüğü** → yan falso miktarı ve yönü.
///   (Sağa doğru şişen çizgi: top önce sağa açılır, sonra sola döner.)
/// Sonra fizik, bu falsoyla tam o hedefe giden gerçek vuruşu bulur.
/// Böylece top hep çizginin ucuna gider ve çizilen yönde döner.
///
/// (Çizginin ekrandaki şeklini birebir taklit etmek perspektif yüzünden
/// yanıltıcıydı: ekranda yakın kısım büyük, uzak kısım küçük görünür.)
class ShotFitter {
  static const double speed = 25;
  static const double maxSpin = 55;

  /// Kirişe oranla bu kadar şişen çizgi en yüksek falsoyu verir.
  static const double fullBulge = 0.22;

  final FreeKickSetup setup;
  final Camera camera;

  ShotFitter(this.setup, this.camera);

  /// Çizgi çok kısaysa ya da kaleye doğru (yukarı) gitmiyorsa null döner.
  /// [power]: adrenalin dolunca çok daha hızlı (füze gibi) vuruş.
  static const double powerSpeed = 36;

  Shot? fit(List<Offset> stroke, {bool power = false}) {
    if (stroke.length < 2 || _length(stroke) < 40) return null;
    if (stroke.last.dy > stroke.first.dy - 30) return null;

    final end = camera.unprojectOnPlaneZ(stroke.last, setup.distance);
    final target = Vec3(
      end.x.clamp(-9.0, 9.0),
      end.y.clamp(0.25, 3.6),
      setup.distance,
    );
    final spin = -bulge(stroke) / fullBulge * maxSpin;
    return aimAt(setup, target,
        speed: power ? powerSpeed : speed, spin: spin.clamp(-maxSpin, maxSpin));
  }

  /// Çizginin kirişten en çok saptığı yerin, kiriş boyuna oranı.
  /// Artı = (yukarı doğru çizerken) sağa şişme.
  static double bulge(List<Offset> stroke) {
    final a = stroke.first, b = stroke.last;
    final chord = b - a;
    final len = chord.distance;
    if (len < 1) return 0;
    final ux = chord.dx / len, uy = chord.dy / len;
    // Yukarı giden yönün sağı: (-uy, ux).
    final nx = -uy, ny = ux;
    var best = 0.0;
    for (final p in stroke) {
      final d = (p.dx - a.dx) * nx + (p.dy - a.dy) * ny;
      if (d.abs() > best.abs()) best = d;
    }
    return best / len;
  }

  /// Engelleri yok sayan uçuş: kale çizgisine varana ya da yere düşene kadar.
  static List<Vec3> trajectory(FreeKickSetup setup, Shot shot,
      {double dt = 1 / 120}) {
    var s = BallState(
      pos: setup.ballStart,
      vel: shot.velocity,
      spin: Vec3(0, shot.sideSpin, 0),
    );
    final out = <Vec3>[s.pos];
    for (var t = 0.0; t < 3.0; t += dt) {
      s = BallPhysics.step(s, dt, wind: setup.wind);
      if (s.pos.z >= setup.distance) {
        final prev = out.last;
        final k = (setup.distance - prev.z) / (s.pos.z - prev.z);
        out.add(prev.lerp(s.pos, k));
        break;
      }
      out.add(s.pos);
      if (s.pos.y < 0) break;
    }
    return out;
  }

  /// Verilen hız ve yan falsoyla [target] noktasına (kale çizgisinde) giden vuruş.
  ///
  /// "Nişan kaydırma" yöntemi: önce hedefe düz nişan alınır, uçuş
  /// hesaplanır, top nereye saptıysa nişan o kadar ters yöne kaydırılır.
  /// Birkaç turda falso ne kadar güçlü olursa olsun hedefe oturur.
  /// Rakip atışları için de kullanılır.
  static Shot aimAt(FreeKickSetup setup, Vec3 target,
      {double speed = 26, double spin = 0}) {
    // Islak top şakası: falso neredeyse yok, top biraz yavaş.
    if (setup.pranks.contains(Prank.wetBall)) {
      spin *= 0.25;
      speed *= 0.9;
    }
    final from = setup.ballStart;

    Shot toward(double ax, double ay) {
      final aim = Vec3(ax, ay, setup.distance);
      final t0 = (aim - from).length / speed * 1.1;
      return Shot(
        Vec3(
          (aim.x - from.x) / t0,
          (aim.y - from.y) / t0 + 0.5 * BallPhysics.g * t0,
          setup.distance / t0,
        ),
        spin,
      );
    }

    var ax = target.x, ay = target.y;
    var best = toward(ax, ay);
    var bestMiss = double.infinity;
    for (var i = 0; i < 30; i++) {
      final shot = toward(ax, ay);
      final end = trajectory(setup, shot).last;
      if (end.z < setup.distance - 0.01) {
        // Kaleye varmadan yere düştü: nişanı yükselt.
        ay += 0.5;
        continue;
      }
      final dx = target.x - end.x, dy = target.y - end.y;
      final miss = math.sqrt(dx * dx + dy * dy);
      if (miss < bestMiss) {
        bestMiss = miss;
        best = shot;
      }
      if (miss < 0.02) break;
      ax += dx * 0.85;
      ay += dy * 0.85;
    }
    return best;
  }

  static double _length(List<Offset> pts) {
    var l = 0.0;
    for (var i = 1; i < pts.length; i++) {
      l += (pts[i] - pts[i - 1]).distance;
    }
    return l;
  }

  /// Çoklu çizgiyi yay uzunluğuna göre [n] eşit aralıklı noktaya böler.
  static List<Offset> resample(List<Offset> pts, int n) {
    if (pts.length == 1) return List.filled(n, pts.first);
    final total = _length(pts);
    if (total == 0) return List.filled(n, pts.first);
    final out = <Offset>[pts.first];
    final step = total / (n - 1);
    var acc = 0.0;
    var next = step;
    for (var i = 1; i < pts.length && out.length < n - 1; i++) {
      final a = pts[i - 1], b = pts[i];
      final seg = (b - a).distance;
      while (seg > 0 && acc + seg >= next && out.length < n - 1) {
        out.add(Offset.lerp(a, b, (next - acc) / seg)!);
        next += step;
      }
      acc += seg;
    }
    while (out.length < n) {
      out.add(pts.last);
    }
    out[n - 1] = pts.last;
    return out;
  }
}

/// Türev gerektirmeyen basit en küçükleme (Nelder–Mead simpleks).
List<double> nelderMead(
  double Function(List<double>) f,
  List<double> x0,
  List<double> steps, {
  int maxIterations = 200,
  double tolerance = 1e-9,
}) {
  final n = x0.length;
  final simplex = <List<double>>[List.of(x0)];
  for (var i = 0; i < n; i++) {
    simplex.add(List.of(x0)..[i] += steps[i]);
  }
  final values = [for (final x in simplex) f(x)];

  List<double> combine(List<double> a, List<double> b, double t) =>
      [for (var i = 0; i < n; i++) a[i] + (b[i] - a[i]) * t];

  for (var iter = 0; iter < maxIterations; iter++) {
    final order = List.generate(n + 1, (i) => i)
      ..sort((a, b) => values[a].compareTo(values[b]));
    final s = [for (final i in order) simplex[i]];
    final v = [for (final i in order) values[i]];
    simplex
      ..clear()
      ..addAll(s);
    values
      ..clear()
      ..addAll(v);

    if ((values[n] - values[0]).abs() < tolerance) break;

    final centroid = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        centroid[j] += simplex[i][j] / n;
      }
    }
    final worst = simplex[n];
    final reflected = combine(centroid, worst, -1);
    final fr = f(reflected);

    if (fr < values[0]) {
      final expanded = combine(centroid, worst, -2);
      final fe = f(expanded);
      if (fe < fr) {
        simplex[n] = expanded;
        values[n] = fe;
      } else {
        simplex[n] = reflected;
        values[n] = fr;
      }
    } else if (fr < values[n - 1]) {
      simplex[n] = reflected;
      values[n] = fr;
    } else {
      final contracted = combine(centroid, worst, 0.5);
      final fc = f(contracted);
      if (fc < values[n]) {
        simplex[n] = contracted;
        values[n] = fc;
      } else {
        for (var i = 1; i <= n; i++) {
          simplex[i] = combine(simplex[0], simplex[i], 0.5);
          values[i] = f(simplex[i]);
        }
      }
    }
  }
  var bestIndex = 0;
  for (var i = 1; i <= n; i++) {
    if (values[i] < values[bestIndex]) bestIndex = i;
  }
  return simplex[bestIndex];
}
