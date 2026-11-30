import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../physics/camera.dart';
import '../physics/free_kick.dart';
import '../physics/vec3.dart';
import 'inkick_game.dart';
import 'kits.dart';
import 'projector.dart';
import 'scene3d.dart';

/// Arka plan: gökyüzü, tribün, hareketli seyirciler, panolar, çim, çizgiler.
///
/// Durağan parçalar kamera değişince bir kez çizilip resim olarak saklanır.
/// Seyirciler [crowdGroups] gruba ayrılır; her grup ayrı resimdir ve
/// tribün coşkusuna göre farklı zamanlarda zıplar. Coşku yüksekken
/// "kollar havada" resimleri kullanılır, tribünde flaşlar patlar.
class StadiumBackdrop extends Component with HasGameReference<InkickGame> {
  static const crowdGroups = 4;

  Camera? _builtFor;
  bool _builtWithGrass = false;
  Picture? _back, _front;
  final List<Picture> _calm = [], _wild = [];
  double _crowdPpm = 20;
  Rect _standRect = Rect.zero;

  double _time = 0;
  final _rng = math.Random();
  final List<_Flash> _flashes = [];
  final List<_Flag> _flags = [];
  final List<_Smoke> _smoke = [];
  final List<Offset> _flares = [];

  void _rebuild(Camera cam) {
    _disposeAll();
    final s = game.setup;
    final size = Size(game.size.x, game.size.y);
    _back = _record((c) => _paintBack(c, cam, s, size));
    for (var g = 0; g < crowdGroups; g++) {
      _calm.add(_record((c) => _paintCrowd(c, cam, s, size, g, wild: false, away: game.wallKit)));
      _wild.add(_record((c) => _paintCrowd(c, cam, s, size, g, wild: true, away: game.wallKit)));
    }
    _front = _record((c) => _paintFront(c, cam, s, size, game.grass));
    _builtWithGrass = game.grass != null;
    final standZ = s.distance + _standGap;
    _crowdPpm = cam.pixelsPerMeter(Vec3(0, _baseY, standZ + 6));
    final bottom = cam.project(Vec3(0, _baseY, standZ)).dy;
    _standRect = Rect.fromLTRB(0, 0, size.width, bottom);
    _placeFlags(cam, s, size);
    _builtFor = cam;
  }

  Picture _record(void Function(Canvas) paint) {
    final rec = PictureRecorder();
    paint(Canvas(rec));
    return rec.endRecording();
  }

  @override
  void update(double dt) {
    _time += dt;
    final e = game.crowdEnergy;
    // Coşku yüksekken tribünde fotoğraf flaşları.
    if (e > 0.55 && _rng.nextDouble() < (e - 0.5) * dt * 60) {
      _flashes.add(_Flash(
        Offset(_rng.nextDouble() * _standRect.width,
            _rng.nextDouble() * _standRect.bottom),
      ));
    }
    for (final f in _flashes) {
      f.age += dt;
    }
    _flashes.removeWhere((f) => f.age > 0.18);

    // Ultras coşunca renkli duman meşaleleri yakar.
    if (e > 0.5 && _flares.isNotEmpty) {
      for (final f in _flares) {
        if (_rng.nextDouble() < dt * 14) {
          _smoke.add(_Smoke(
            f.translate((_rng.nextDouble() - 0.5) * 6, 0),
            _flares.indexOf(f).isEven ? const Color(0xFFFF3B3B) : const Color(0xFF3BFF7A),
            _crowdPpm,
          ));
        }
      }
    }
    for (final m in _smoke) {
      m.age += dt;
      m.pos = m.pos.translate(m.drift * dt, -m.rise * dt);
    }
    _smoke.removeWhere((m) => m.age > m.life);
  }

  /// Tribüne dalgalanan bayraklar ve ultrasların meşale yerleri.
  void _placeFlags(Camera cam, FreeKickSetup s, Size size) {
    _flags.clear();
    _flares.clear();
    final standZ = s.distance + _standGap;
    final r = math.Random(11);
    const pairs = [
      (Color(0xFFE53935), Color(0xFFFFFFFF)),
      (Color(0xFF1E88E5), Color(0xFFFDD835)),
      (Color(0xFF43A047), Color(0xFFFFFFFF)),
      (Color(0xFF8E24AA), Color(0xFFFF7043)),
    ];
    for (var i = 0; i < 9; i++) {
      final row = 2 + r.nextInt(16);
      final base = cam.project(Vec3(-_halfX + r.nextDouble() * 2 * _halfX, _baseY + _rise * row,
          standZ + _depth * row));
      if (base.dx < 0 || base.dx > size.width || base.dy < 30) continue;
      final ultra = isUltra(base, row, size.width);
      final pair = ultra
          ? (const Color(0xFF111111), const Color(0xFFE53935))
          : pairs[r.nextInt(pairs.length)];
      _flags.add(_Flag(base, pair.$1, pair.$2, r.nextDouble() * 6));
    }
    // Ultras bloğundan meşaleler.
    for (var i = 0; i < 3; i++) {
      final row = 4 + i * 3;
      for (var x = -_halfX; x < _halfX; x += 1.3) {
        final base = cam.project(Vec3(x, _baseY + _rise * row, standZ + _depth * row));
        if (isUltra(base, row, size.width) && base.dx < size.width - 10 && r.nextDouble() < 0.5) {
          _flares.add(base.translate(0, -0.9 * _crowdPpm));
          break;
        }
      }
    }
  }

  /// Bir grubun bu andaki zıplaması (piksel, yukarı artı).
  double _bounce(int g, double energy) {
    final phase = g * 2 * math.pi / crowdGroups;
    final freq = 1.6 + energy * 1.4; // coştukça hızlanır
    final wave = math.sin(_time * freq * 2 * math.pi + phase);
    final amp = (0.04 + energy * 0.32) * _crowdPpm;
    return amp * (energy > 0.45 ? wave.abs() : (wave + 1) / 2);
  }

  @override
  void render(Canvas canvas) {
    final cam = game.camera3d;
    if (!identical(cam, _builtFor) || _back == null || (!_builtWithGrass && game.grass != null)) {
      _rebuild(cam);
    }

    canvas.save();
    game.applyZoom(canvas);
    canvas.drawPicture(_back!);
    final energy = game.crowdEnergy;
    final wild = energy > 0.5;
    for (var g = 0; g < crowdGroups; g++) {
      canvas.save();
      canvas.translate(0, -_bounce(g, energy));
      canvas.drawPicture(wild ? _wild[g] : _calm[g]);
      canvas.restore();
    }
    final flash = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final f in _flashes) {
      flash.color = Color.fromRGBO(255, 255, 255, 1 - f.age / 0.18);
      canvas.drawCircle(f.pos, 3.5, flash);
    }
    _renderFlags(canvas, energy);
    _renderSmoke(canvas, energy);
    canvas.drawPicture(_front!);
    canvas.restore();
  }

  void _renderFlags(Canvas c, double energy) {
    final pole = Paint()
      ..color = const Color(0xFFDDDDDD)
      ..strokeWidth = math.max(1, 0.04 * _crowdPpm);
    final speed = 3 + energy * 6;
    final flagW = 1.3 * _crowdPpm, flagH = 0.8 * _crowdPpm;
    for (final f in _flags) {
      // Coşku arttıkça bayrak daha yüksekte ve daha hızlı sallanır.
      final swing = math.sin(_time * (1.2 + energy * 2) + f.phase) * 0.35 * (0.4 + energy);
      final top = f.base + Offset(math.sin(swing) * 2.2 * _crowdPpm, -math.cos(swing) * 2.2 * _crowdPpm);
      c.drawLine(f.base, top, pole);
      for (final half in const [0, 1]) {
        final path = Path();
        const n = 8;
        for (var i = 0; i <= n; i++) {
          final u = i / n;
          final wave = math.sin(_time * speed + u * 5 + f.phase) * 0.12 * _crowdPpm * u;
          final pt = top + Offset(u * flagW, flagH * half / 2 + wave);
          i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        for (var i = n; i >= 0; i--) {
          final u = i / n;
          final wave = math.sin(_time * speed + u * 5 + f.phase) * 0.12 * _crowdPpm * u;
          final pt = top + Offset(u * flagW, flagH * (half + 1) / 2 + wave);
          path.lineTo(pt.dx, pt.dy);
        }
        c.drawPath(path..close(), Paint()..color = half == 0 ? f.a : f.b);
      }
    }
  }

  void _renderSmoke(Canvas c, double energy) {
    final p = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    for (final m in _smoke) {
      final t = m.age / m.life;
      p.color = m.color.withValues(alpha: 0.45 * (1 - t));
      c.drawCircle(m.pos, m.size * (0.5 + t * 1.6), p);
    }
    if (energy > 0.5) {
      final glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      for (var i = 0; i < _flares.length; i++) {
        glow.color = (i.isEven ? const Color(0xFFFF6A3B) : const Color(0xFF7BFF9E))
            .withValues(alpha: 0.7 + 0.3 * math.sin(_time * 30 + i));
        c.drawCircle(_flares[i], 0.12 * _crowdPpm + 2, glow);
      }
    }
  }

  void _disposeAll() {
    _back?.dispose();
    _front?.dispose();
    for (final p in [..._calm, ..._wild]) {
      p.dispose();
    }
    _calm.clear();
    _wild.clear();
    _back = _front = null;
  }

  @override
  void onRemove() {
    _disposeAll();
    super.onRemove();
  }
}

class _Flash {
  final Offset pos;
  double age = 0;
  _Flash(this.pos);
}

// Tribün ölçüleri.
const _standGap = 11.0; // kale çizgisinden tribüne
const _rows = 30;
const _rise = 0.45, _depth = 0.85, _baseY = 1.6;
const _halfX = 45.0;

// Renkler (güneşli öğleden sonra).
const _skyTop = Color(0xFF2E7BD6);
const _skyLow = Color(0xFFA8DBF7);

void _paintBack(Canvas c, Camera cam, FreeKickSetup s, Size size) {
  final pr = Projector(cam);
  final w = size.width, h = size.height;
  final horizon = cam.principalY;

  c.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = Gradient.linear(
        Offset.zero,
        Offset(0, math.max(horizon, 40)),
        [_skyTop, _skyLow],
      ),
  );
  final cloud = Paint()
    ..color = const Color(0xCCFFFFFF)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  for (final (fx, fy, r) in const [(0.2, 0.25, 34.0), (0.32, 0.18, 26.0), (0.75, 0.3, 40.0), (0.88, 0.22, 24.0)]) {
    c.drawOval(
      Rect.fromCenter(center: Offset(w * fx, horizon * fy), width: r * 3, height: r),
      cloud,
    );
  }

  final standZ = s.distance + _standGap;
  pr.fillPolygon(c, [
    Vec3(-_halfX, _baseY, standZ),
    Vec3(_halfX, _baseY, standZ),
    Vec3(_halfX, _baseY + _rise * _rows, standZ + _depth * _rows),
    Vec3(-_halfX, _baseY + _rise * _rows, standZ + _depth * _rows),
  ], Paint()..color = const Color(0xFF2A3550));
  final step = Paint()..color = const Color(0xFF3B4870);
  for (var r = 0; r < _rows; r++) {
    final y = _baseY + _rise * r, z = standZ + _depth * r;
    pr.fillPolygon(c, [
      Vec3(-_halfX, y, z), Vec3(_halfX, y, z), Vec3(_halfX, y + 0.06, z), Vec3(-_halfX, y + 0.06, z),
    ], step);
  }
}

const _crowdColors = [
  Color(0xFFE53935), Color(0xFF1E88E5), Color(0xFFFDD835), Color(0xFFFFFFFF),
  Color(0xFF43A047), Color(0xFFFF7043), Color(0xFF8E24AA), Color(0xFFEC407A),
  Color(0xFF26C6DA), Color(0xFF212121),
];
const _skins = [
  Color(0xFFF1C27D), Color(0xFFE0AC69), Color(0xFFC68642),
  Color(0xFF8D5524), Color(0xFFFFDBAC), Color(0xFF5C3A21),
];

/// Bir seyirci grubunu çizer. Tüm gruplar aynı rastgele diziyi izler,
/// böylece her taraftarın rengi ve yeri iki çizimde de aynı kalır.
void _paintCrowd(Canvas c, Camera cam, FreeKickSetup s, Size size, int group,
    {required bool wild, Kit away = const Kit(Color(0xFFE53935), Color(0xFFFFFFFF), Color(0xFFE53935))}) {
  final pr = Projector(cam);
  final w = size.width;
  final standZ = s.distance + _standGap;
  final rng = math.Random(7);
  final body = Paint();
  final arm = Paint()..strokeCap = StrokeCap.round;
  var index = 0;
  // Arkadan öne: öndeki sıra arkadakinin altını kapatır.
  for (var r = _rows - 1; r >= 0; r--) {
    final y = _baseY + _rise * r, z = standZ + _depth * r;
    final ppm = pr.ppm(Vec3(0, y, z));
    for (var x = -_halfX; x < _halfX; x += 0.62) {
      final empty = rng.nextDouble() < 0.06;
      final jx = x + rng.nextDouble() * 0.2;
      final shirt = _crowdColors[rng.nextInt(_crowdColors.length)];
      final skin = _skins[rng.nextInt(_skins.length)];
      final temper = rng.nextDouble(); // ne kadar kolay coşar
      final g = rng.nextInt(StadiumBackdrop.crowdGroups);
      final look = rng.nextDouble(); // aksesuar: şapka, boya, saç…
      final accent = _crowdColors[rng.nextInt(_crowdColors.length)];
      final hairCol = _hairCols[rng.nextInt(_hairCols.length)];
      final kid = rng.nextDouble() < 0.08;
      index++;
      if (empty || g != group) continue;
      final base = pr.project(Vec3(jx, y, z));
      if (base.dx < -20 || base.dx > w + 20 || base.dy < -60) continue;

      // Sağdaki blokta maskeli ultras grubu: siyah giyim, kar maskesi.
      final ultra = isUltra(base, r, w);
      final scale = kid && !ultra ? 0.72 : 1.0;
      final bw = 0.44 * ppm * scale, bh = 0.55 * ppm * scale;
      final hr = 0.12 * ppm * (kid ? 0.85 : 1);
      final head = base.translate(0, -bh - hr);
      // Tribün blokları: solda bizim taraftar (turkuaz/beyaz), ortada karışık ama
      // yumuşak tonlar, sağda rakip taraftar (forma rengi). Arka sıralar loşlaşır.
      final zone = base.dx / w;
      final Color team;
      if (ultra) {
        team = const Color(0xFF26304A);
      } else if (zone < 0.34) {
        team = temper < 0.72 ? Kit.home.shirt : const Color(0xFFF2F2F2);
      } else if (zone > 0.66) {
        team = temper < 0.72 ? away.shirt : away.shorts;
      } else {
        team = Color.lerp(shirt, const Color(0xFF8A93A8), 0.35)!;
      }
      final dress = Color.lerp(team, const Color(0xFF242E4A), (r / _rows) * 0.45)!;
      final armsUp = ultra || (wild ? temper < 0.8 : temper < 0.2);
      if (armsUp) {
        arm
          ..color = dress
          ..strokeWidth = math.max(1, 0.1 * ppm);
        // Coşkulu hâlde kollar daha yukarıda ve açık.
        final spread = wild ? 0.95 : 0.8, lift = wild ? 0.42 : 0.3;
        final l = head.translate(-bw * spread, -lift * ppm);
        final rr = head.translate(bw * spread, -lift * ppm);
        c.drawLine(base.translate(-bw / 2, -bh * 0.9), l, arm);
        c.drawLine(base.translate(bw / 2, -bh * 0.9), rr, arm);
        body.color = skin;
        c.drawCircle(l, 0.06 * ppm, body);
        c.drawCircle(rr, 0.06 * ppm, body);
      }
      // Mürekkep hatlı gövde ve baş (oyuncularla aynı çizgi roman tarzı).
      final ink = math.max(0.7, 0.045 * ppm);
      final torso = RRect.fromRectAndRadius(
        Rect.fromLTWH(base.dx - bw / 2, base.dy - bh, bw, bh),
        Radius.circular(bw * 0.35),
      );
      body.color = _ink;
      c.drawRRect(torso.inflate(ink), body);
      c.drawCircle(head, hr + ink, body);
      body.color = dress;
      c.drawRRect(torso, body);
      // Cel ışık: gövdenin sol üstü aydınlık.
      body.color = const Color(0x33FFF0D0);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(base.dx - bw / 2, base.dy - bh, bw * 0.45, bh * 0.6), Radius.circular(bw * 0.3)),
          body);
      _paintHead(c, head, hr, skin, hairCol, accent, ultra: ultra, look: look);
      // Coşkulu hâlde bazıları atkı sallar (bayrak renkli değil, rastgele).
      if (wild && index % 9 == 0) {
        final scarf = Paint()
          ..color = _crowdColors[(index ~/ 9) % _crowdColors.length]
          ..strokeWidth = math.max(1.5, 0.12 * ppm)
          ..strokeCap = StrokeCap.round;
        final top = head.translate(0, -0.55 * ppm);
        c.drawLine(top.translate(-bw, 0), top.translate(bw, -0.1 * ppm), scarf);
      }
    }
  }
}

void _paintFront(Canvas c, Camera cam, FreeKickSetup s, Size size, Image? grass) {
  final pr = Projector(cam);
  final d = s.distance;
  final standZ = d + _standGap;

  // Çatı gölgesi: tribünün üst sıraları loş (göz sahaya odaklansın).
  final standBottom = cam.project(Vec3(0, _baseY, standZ)).dy;
  if (standBottom > 0) {
    c.drawRect(
      Rect.fromLTRB(0, -200, size.width, standBottom),
      Paint()
        ..shader = Gradient.linear(Offset(0, standBottom - 260), Offset(0, standBottom),
            [const Color(0x8C0E1226), const Color(0x00000000)]),
    );
  }

  // Tribünün ön duvarı.
  pr.fillPolygon(c, [
    Vec3(-_halfX, 0, standZ), Vec3(_halfX, 0, standZ), Vec3(_halfX, _baseY, standZ), Vec3(-_halfX, _baseY, standZ),
  ], Paint()..color = const Color(0xFF1E2740));

  // Dokulu, şeritli çim.
  paintGrass(c, cam, grass, cam.pos.z + 0.8, standZ, d - 48, d + 6);
  // Panoların arkasındaki koyu şerit (gölgede kalan çim).
  pr.fillPolygon(c, [
    Vec3(-60, 0, d + 5.5), Vec3(60, 0, d + 5.5), Vec3(60, 0, standZ), Vec3(-60, 0, standZ),
  ], Paint()..color = const Color(0xB0123A16));

  // Saha çizgileri.
  final line = Paint()..color = const Color(0xEEFFFFFF);
  const lw = 0.12;
  pr.groundLine(c, Vec3(-40, 0, d), Vec3(40, 0, d), lw, line);
  for (final (hw, depthBox) in const [(20.16, 16.5), (9.16, 5.5)]) {
    pr.groundLine(c, Vec3(-hw, 0, d), Vec3(-hw, 0, d - depthBox), lw, line);
    pr.groundLine(c, Vec3(hw, 0, d), Vec3(hw, 0, d - depthBox), lw, line);
    pr.groundLine(c, Vec3(-hw, 0, d - depthBox), Vec3(hw, 0, d - depthBox), lw, line);
  }
  final spot = Vec3(0, 0, d - 11);
  pr.fillPolygon(c, [
    for (var i = 0; i < 16; i++)
      Vec3(math.cos(i / 16 * 2 * math.pi) * 0.12, 0.005, spot.z + math.sin(i / 16 * 2 * math.pi) * 0.12),
  ], line);
  final maxA = math.acos(5.5 / 9.15);
  Vec3 arc(double a) => Vec3(9.15 * math.sin(a), 0, spot.z - 9.15 * math.cos(a));
  for (var i = 0; i < 20; i++) {
    final a0 = -maxA + 2 * maxA * i / 20, a1 = -maxA + 2 * maxA * (i + 1) / 20;
    pr.groundLine(c, arc(a0), arc(a1), lw, line);
  }

  // Reklamsız panolar.
  const boards = [
    Color(0xFF1E88E5), Color(0xFFFDD835), Color(0xFFE53935), Color(0xFF43A047), Color(0xFFFF7043),
  ];
  final bz = d + 5.0;
  for (var i = 0; i < 14; i++) {
    final x0 = -42 + i * 6.0, x1 = x0 + 5.9;
    final col = boards[i % boards.length];
    pr.fillPolygon(c, [Vec3(x0, 0, bz), Vec3(x1, 0, bz), Vec3(x1, 0.9, bz), Vec3(x0, 0.9, bz)],
        Paint()..color = shade(col, -0.15));
    pr.fillPolygon(c, [Vec3(x0, 0.55, bz), Vec3(x1, 0.55, bz), Vec3(x1, 0.9, bz), Vec3(x0, 0.9, bz)],
        Paint()..color = col);
    pr.fillPolygon(c, [Vec3(x0, 0.84, bz), Vec3(x1, 0.84, bz), Vec3(x1, 0.9, bz), Vec3(x0, 0.9, bz)],
        Paint()..color = const Color(0x66FFFFFF));
    final outline = pr.polygon([Vec3(x0, 0, bz), Vec3(x1, 0, bz), Vec3(x1, 0.9, bz), Vec3(x0, 0.9, bz)]);
    if (outline != null) {
      c.drawPath(outline, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = _ink);
    }
  }
}

/// Mürekkep rengi (3B çizicideki kenar çizgileriyle aynı).
const _ink = Color(0xFF160B1C);

const _hairCols = [
  Color(0xFF111111), Color(0xFF3B2A1A), Color(0xFF6B4423), Color(0xFFD9B26F),
  Color(0xFFB5452A), Color(0xFF9E9E9E),
];

/// Ultras bloğu: ekranın sağında, alt-orta sıralarda.
bool isUltra(Offset base, int row, double width) =>
    base.dx > width * 0.64 && row >= 3 && row <= 14;

/// Taraftarın başı: saç, şapka, yüz boyası, gözlük ya da ultras maskesi.
void _paintHead(Canvas c, Offset head, double r, Color skin, Color hair, Color accent,
    {required bool ultra, required double look}) {
  final p = Paint();
  if (ultra) {
    // Kar maskesi: siyah baş, göz yarığında ten rengi.
    p.color = const Color(0xFF2A2F3A);
    c.drawCircle(head, r * 1.05, p);
    p.color = skin;
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: head.translate(0, -r * 0.15), width: r * 1.3, height: r * 0.38),
            Radius.circular(r * 0.2)),
        p);
    return;
  }
  p.color = skin;
  c.drawCircle(head, r, p);
  if (look < 0.22) {
    // Şapka (kasket): tepe + siper.
    p.color = accent;
    c.drawArc(Rect.fromCircle(center: head, radius: r * 1.08), math.pi, math.pi, true, p);
    c.drawRect(Rect.fromLTWH(head.dx - r * 1.3, head.dy - r * 0.15, r * 1.4, r * 0.28), p);
  } else if (look < 0.34) {
    // Bere: yuvarlak, ponponlu.
    p.color = accent;
    c.drawArc(Rect.fromCircle(center: head, radius: r * 1.1), math.pi * 1.02, math.pi * 0.96, true, p);
    p.color = const Color(0xFFFFFFFF);
    c.drawCircle(head.translate(0, -r * 1.15), r * 0.3, p);
  } else if (look < 0.48) {
    // Yüz boyası: iki renkli yanak şeritleri + saç.
    p.color = hair;
    c.drawArc(Rect.fromCircle(center: head, radius: r * 1.03), math.pi * 1.05, math.pi * 0.9, true, p);
    p.color = accent;
    c.drawRect(Rect.fromLTWH(head.dx - r * 0.75, head.dy, r * 0.4, r * 0.35), p);
    c.drawRect(Rect.fromLTWH(head.dx + r * 0.35, head.dy, r * 0.4, r * 0.35), p);
  } else if (look < 0.56) {
    // Kel: sadece ışık.
    p.color = const Color(0x40FFFFFF);
    c.drawCircle(head.translate(-r * 0.3, -r * 0.35), r * 0.35, p);
  } else if (look < 0.66) {
    // Güneş gözlüğü + saç.
    p.color = hair;
    c.drawArc(Rect.fromCircle(center: head, radius: r * 1.03), math.pi * 1.05, math.pi * 0.9, true, p);
    p.color = const Color(0xFF111111);
    c.drawRect(Rect.fromLTWH(head.dx - r * 0.75, head.dy - r * 0.2, r * 1.5, r * 0.32), p);
  } else if (look < 0.74) {
    // Uzun saç: başın iki yanına sarkar.
    p.color = hair;
    c.drawArc(Rect.fromCircle(center: head, radius: r * 1.08), math.pi * 0.9, math.pi * 1.2, true, p);
    c.drawRect(Rect.fromLTWH(head.dx - r * 1.08, head.dy - r * 0.1, r * 0.35, r * 1.1), p);
    c.drawRect(Rect.fromLTWH(head.dx + r * 0.73, head.dy - r * 0.1, r * 0.35, r * 1.1), p);
  } else {
    // Kısa saç.
    p.color = hair;
    c.drawArc(Rect.fromCircle(center: head, radius: r * 1.03), math.pi * 1.05, math.pi * 0.9, true, p);
  }
}

class _Flag {
  final Offset base;
  final Color a, b;
  final double phase;
  _Flag(this.base, this.a, this.b, this.phase);
}

class _Smoke {
  Offset pos;
  final Color color;
  final double size, rise, drift, life;
  double age = 0;
  _Smoke(this.pos, this.color, double ppm)
      : size = 0.5 * ppm,
        rise = 0.9 * ppm,
        drift = 0.3 * ppm,
        life = 2.2;
}
