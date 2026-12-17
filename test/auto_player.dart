import 'dart:math' as math;

import 'package:inkick/physics/ball.dart';
import 'package:inkick/physics/free_kick.dart';
import 'package:inkick/physics/shot_fitter.dart';
import 'package:inkick/physics/vec3.dart';

/// Kendi kendine oynayan "bilgili oyuncu": barajı aşan ya da dolanan bir atış seçer, kaleciden
/// uzak köşeleri sever, görünmez kaleciyi bilmez. Yalnızca denge testi kullanır; uygulamada yer almaz.
class AutoPlayer {
  AutoPlayer._();

  /// Atış, barajın üstünden ya da yanından geçiyor mu? (Topun barajın hizasındaki yeri.)
  static bool clearsWall(FreeKickSetup st, Shot shot) {
    if (st.wallCount == 0) return true;
    final tr = ShotFitter.trajectory(st, shot);
    Vec3? at;
    for (var i = 1; i < tr.length; i++) {
      if (tr[i].z >= FreeKickSetup.wallDistance) {
        at = tr[i - 1].lerp(tr[i], (FreeKickSetup.wallDistance - tr[i - 1].z) / (tr[i].z - tr[i - 1].z));
        break;
      }
    }
    if (at == null) return true;
    for (var i = 0; i < st.wallCount; i++) {
      var h = st.lizardWall ? 2.35 : FreeKickSetup.wallPlayerHeight(i) * st.wallScale;
      if (st.hasGiraffe && i == st.giraffeIndex) h = FreeKickSetup.giraffeHeight;
      if ((at.x - st.wallPlayerX(i)).abs() < st.wallSpacing / 2 + BallPhysics.radius &&
          at.y < h + 0.15) {
        return false;
      }
    }
    return true;
  }

  /// Bu pozisyon için seçilen atış. [sigma]: nişan hatası (m). [probe]: kalecinin yerini görmek için
  /// atış yapılmamış dünya.
  static Shot pick(FreeKickSetup st, FlightSim probe, math.Random rng, double sigma) {
    final gx = st.goalX, hw = st.goalHW;
    final invisible = st.pranks.contains(Prank.invisibleKeeper);
    final keepers = [for (final k in probe.keepers) k.homeX];
    Shot? best;
    var bestScore = -1e9;
    for (var tries = 0; tries < 8; tries++) {
      final tx = gx + (rng.nextDouble() * 2 - 1) * (hw - 0.35);
      // Çoğunlukla köşelere: üst köşe ya da alt köşe.
      final ty = rng.nextDouble() < 0.5 ? 1.7 + rng.nextDouble() * 0.6 : 0.3 + rng.nextDouble() * 0.9;
      final spin = (rng.nextDouble() * 2 - 1) * 30;
      final nx = tx + (rng.nextDouble() * 2 - 1) * sigma;
      final ny = ty + (rng.nextDouble() * 2 - 1) * sigma * 0.6;
      final speed = 22 + rng.nextDouble() * 6;
      final shot = ShotFitter.aimAt(st, Vec3(nx, ny.clamp(0.1, 3.0), st.distance), speed: speed, spin: spin);
      if (!clearsWall(st, shot)) continue;
      // Kaleciden ne kadar uzak? (Görünmezse bilmez.)
      var score = rng.nextDouble();
      if (!invisible) score = keepers.map((k) => (tx - k).abs()).reduce(math.min);
      if (score > bestScore) {
        bestScore = score;
        best = shot;
      }
      if (score > 1.5) break; // yeterince iyi
    }
    // Hiçbiri barajı aşmadıysa yüksek bir şut dener.
    return best ?? ShotFitter.aimAt(st, Vec3(gx, 2.0, st.distance), speed: 24, spin: 0);
  }
}
