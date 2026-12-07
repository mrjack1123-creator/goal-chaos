import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../game/inkick_game.dart';
import '../physics/vec3.dart';
import '../physics/free_kick.dart';
import 'tur_stub.dart' if (dart.library.html) 'tur_web.dart';

/// Ekran turu (yalnızca geliştirme): `?tur=1&boy=390x844` adresiyle açılınca oyun kendi kendine
/// bütün ekranları ve bölümleri gezer, her önemli anın görüntüsünü geliştirme sunucusuna
/// (tools/serve.dart) gönderir: `ekran_turu/<boy>/<ad>.png`. Sonuçlar `/tur?boy=...` sayfasında
/// küçük resimler olarak görülür. Kayıtlı ilerleme değişmez (`InkickGame.tourMode`).
class Tour {
  Tour._();

  static final key = GlobalKey();
  static InkickGame? game;
  static String size = '390x844';

  /// Görüntü ölçeği (1,5: 390×844 → 585×1266).
  static double pixel = 1.5;

  static Future<void> capture(String name) async {
    // Görüntü alırken oyun zamanı durur; durumun çizilmesi için iki kare beklenir.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    await _capture(name);
  }

  static Future<void> _capture(String name) async {
    final b = key.currentContext?.findRenderObject();
    if (b is! RenderRepaintBoundary) return;
    final img = await b.toImage(pixelRatio: pixel);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;
    await postPng(name, size, data.buffer.asUint8List());
  }

  /// Oyun zamanında [s] sn bekler (kare hızından bağımsız).
  static Future<void> _gw(InkickGame g, double s) async {
    g.tourAdvance(s);
    await _wait(0.01);
  }

  /// Oyunu 1/30 sn'lik adımlarla [cond] doğru olana dek (en çok [maxSeconds] oyun saniyesi) ilerletir.
  static Future<bool> _step(InkickGame g, bool Function() cond, {double maxSeconds = 30}) async {
    var t = 0.0;
    while (!cond() && t < maxSeconds) {
      g.tourAdvance(1 / 30);
      t += 1 / 30;
      if ((t * 30).round() % 60 == 0) await _wait(0.001); // arayüz iş parçacığına nefes
    }
    return cond();
  }

  static Future<void> _wait(double s) => Future.delayed(Duration(milliseconds: (s * 1000).round()));

  /// [cond] doğru olana dek ya da [timeout] sn dolana dek bekler; doğru mu döner.
  static Future<bool> _until(bool Function() cond, {double timeout = 20}) async {
    final end = DateTime.now().add(Duration(milliseconds: (timeout * 1000).round()));
    while (DateTime.now().isBefore(end)) {
      if (cond()) return true;
      await _wait(0.05);
    }
    return cond();
  }

  /// Bölümler: boss'lar, her şakanın tanıtım bölümü ve birkaç sıradan bölüm.
  static const floors = [1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 20, 25, 30];

  // ---- Tanıtım videosu: gerçek vuruşlar, her kare kaydedilir (15 kare/sn).
  static int _vf = 0;

  static Future<void> _vframe(InkickGame g) async {
    g.tourAdvance(1 / 10);
    await WidgetsBinding.instance.endOfFrame;
    await _capture('v_${(_vf++).toString().padLeft(4, '0')}');
  }

  static Future<void> _hold(InkickGame g, double secs) async {
    for (var i = 0; i < (secs * 10).round(); i++) {
      await _vframe(g);
    }
  }

  static Future<void> _waitFor(InkickGame g, bool Function() cond, {double max = 12}) async {
    var t = 0.0;
    while (!cond() && t < max) {
      await _vframe(g);
      t += 1 / 10;
    }
  }

  static Offset _bez(Offset a, Offset c, Offset b, double t) {
    final u = 1 - t;
    return Offset(
      u * u * a.dx + 2 * u * t * c.dx + t * t * b.dx,
      u * u * a.dy + 2 * u * t * c.dy + t * t * b.dy,
    );
  }

  /// Çizgiyi topun üstünden kaleye doğru yavaşça çizer (oyuncunun parmağı gibi), sonra vurur.
  static Future<void> _drawAndShoot(InkickGame g) async {
    final ballX = g.setup.ballX;
    final goal = g.camera3d.project(Vec3(ballX >= 0 ? -2.4 : 2.4, 1.9, g.setup.distance));
    final a = g.ballScreen;
    final mid = Offset((a.dx + goal.dx) / 2, (a.dy + goal.dy) / 2);
    final d = goal - a;
    final len = d.distance;
    final normal = Offset(-d.dy, d.dx) / len * (len * 0.2);
    final ctrl = mid + normal;
    const n = 48;
    final pts = [for (var i = 0; i <= n; i++) _bez(a, ctrl, goal, i / n)];
    g.stroke.clear();
    for (var i = 0; i <= n; i += 3) {
      for (var j = i; j < i + 3 && j <= n; j++) {
        g.stroke.add(pts[j]);
      }
      await _vframe(g);
    }
    await _hold(g, 0.3);
    g.shoot();
    await _waitFor(g, () => g.phase == Phase.flying || g.phase == Phase.result, max: 3);
    await _waitFor(g, () => g.phase == Phase.result, max: 10);
    await _hold(g, 2.6);
    await _waitFor(g, () => g.phase == Phase.aiming, max: 10);
  }

  static Future<void> _video(InkickGame g) async {
    pixel = 2.0;
    g.tourMode = true;
    g.tourFreeze = true;
    g.tutorialActive = false;
    await _until(() => g.isLoaded && g.people != null, timeout: 60);
    await _wait(1.5);
    g.menuPageRequest.value = 'home';
    // ignore: avoid_print
    print('VID menu');
    await _hold(g, 3.5);
    g.closeMenu();
    g.tutorialActive = true;
    // ignore: avoid_print
    print('VID kart1');
    await _hold(g, 2.5);
    g.tutorialActive = false;
    // ignore: avoid_print
    print('VID vurus1');
    await _waitFor(g, () => g.phase == Phase.aiming, max: 8);
    await _drawAndShoot(g);
    // ignore: avoid_print
    print('VID kart2');
    g.adminJump(16); // dev top şakası
    await _hold(g, 4.0);
    // ignore: avoid_print
    print('VID vurus2');
    await _waitFor(g, () => g.phase == Phase.aiming, max: 8);
    await _drawAndShoot(g);
    // ignore: avoid_print
    print('VID boss');
    g.adminJump(10); // kertenkele adamlar
    await _hold(g, 5.0);
    // ignore: avoid_print
    print('VID son');
    g.openMenu();
    g.menuPageRequest.value = 'home';
    await _hold(g, 3.5);
    // ignore: avoid_print
    print('VID bitti $_vf');
    await postPng('_bitti', size, const []);
  }

  /// App Store ekran görüntüleri: 440x956 mantıksal boyut, 3 kat çözünürlük = 1320x2868 (6.9" iPhone).
  static Future<void> _shots(InkickGame g) async {
    pixel = 3.0;
    g.tourMode = true;
    g.tourFreeze = true;
    g.tutorialActive = false;
    await _until(() => g.isLoaded && g.people != null, timeout: 60);
    await _wait(2);
    // 1) Ana menü (test etiketi yok: henüz adminJump yapılmadı)
    g.menuPageRequest.value = 'home';
    await _gw(g, 1.2);
    await capture('s1_ana_menu');
    // 2) Oyun: ilk bölüm, eğitici kart
    g.closeMenu();
    g.tutorialActive = true;
    await _gw(g, 2.2);
    await capture('s2_bolum_karti');
    // 3) Çizgi çiziliyor (kart kapandıktan sonra)
    g.tutorialActive = false;
    await _step(g, () => g.phase == Phase.aiming && g.clock - g.floorIntroAt > 0.5, maxSeconds: 6);
    final a = g.ballScreen;
    final goal = g.camera3d.project(Vec3(g.setup.ballX >= 0 ? -2.4 : 2.4, 1.9, g.setup.distance));
    final mid = Offset((a.dx + goal.dx) / 2, (a.dy + goal.dy) / 2);
    final d = goal - a;
    final len = d.distance;
    final normal = Offset(-d.dy, d.dx) / len * (len * 0.2);
    final ctrl = mid + normal;
    final pts = [for (var i = 0; i <= 48; i++) _bez(a, ctrl, goal, i / 48)];
    g.stroke.clear();
    for (var i = 0; i <= 30; i++) {
      g.stroke.add(pts[i]);
    }
    await _gw(g, 0.1);
    await capture('s3_cizgi_ciziliyor');
    // 4) Vuruş ve uçuş
    for (var i = 31; i <= 48; i++) {
      g.stroke.add(pts[i]);
    }
    g.shoot();
    await _step(g, () => g.phase == Phase.flying, maxSeconds: 4);
    await _gw(g, 0.35);
    await capture('s4_top_ucuyor');
    // 5) Sonuç: gol/kurtarış
    await _step(g, () => g.phase == Phase.result, maxSeconds: 10);
    await _gw(g, 0.5);
    await capture('s5_sonuc');
    // 6) Şaka kartı (dev top)
    g.adminJump(16);
    await _gw(g, 0.6);
    await capture('s6_saka_karti');
    // 7) Boss kartı (kertenkele adamlar)
    g.adminJump(10);
    await _gw(g, 0.8);
    await capture('s7_boss');
    // 8) Trol rehberi (menü)
    g.openMenu();
    g.menuPageRequest.value = 'guide';
    await _gw(g, 1.2);
    await capture('s8_rehber');
    await postPng('_bitti', size, const []);
  }

  static Future<void> run(InkickGame game) async {
    try {
      if (Uri.base.queryParameters['shots'] == '1') {
        await _shots(game);
        return;
      }
      if (Uri.base.queryParameters['video'] == '1') {
        await _video(game);
        return;
      }
      await _run(game);
    } catch (e, st) {
      // ignore: avoid_print
      print('TUR HATASI: $e $st');
    }
  }

  /// Yeni şakalar: her biri için kart, nişan, vuruş, uçuş ve sonuç görüntüsü.
  static Future<void> _newPranks(InkickGame game) async {
    game.menuPageRequest.value = 'home';
    game.autoPlay = true;
    game.infiniteTries = true;
    for (final p in [Prank.mirrorScreen, Prank.tiltCam, Prank.wetBall, Prank.giantWall, Prank.twoBalls]) {
      game.adminJump(8, pranks: {p});
      final id = 'p_${p.name}';
      await _gw(game, 0.7);
      await capture('${id}_1_kart');
      await _step(game, () => game.clock - game.floorIntroAt > 3.9 || game.phase != Phase.aiming);
      if (game.phase == Phase.aiming) await capture('${id}_2_nisan');
      await _step(game, () => game.phase == Phase.runUp);
      await _gw(game, 0.35);
      await capture('${id}_3_vurus');
      await _step(game, () => game.phase == Phase.flying || game.phase == Phase.result);
      if (game.phase == Phase.flying) {
        await _gw(game, 0.4);
        await capture('${id}_4_ucus');
      }
      if (await _step(game, () => game.phase == Phase.result)) {
        await _gw(game, 0.5);
        await capture('${id}_5_sonuc');
      }
    }
  }

  static Future<void> _run(InkickGame game) async {
    Tour.game = game;
    game.tourMode = true;
    game.tourFreeze = true; // oyun zamanını yalnızca tur ilerletir
    game.tutorialActive = false;
    // Oyunun yüklenmesini bekle.
    await _until(() => game.isLoaded && game.people != null, timeout: 60);
    await _wait(1.5);

    // Yalnızca yeni şakalar: ?yeni=1
    if (Uri.base.queryParameters['yeni'] == '1') {
      await _newPranks(game);
      await postPng('_bitti', size, const []);
      return;
    }

    // 1) Menü sayfaları
    for (final page in ['home', 'balls', 'howTo', 'guide', 'credits', 'admin', 'profile']) {
      game.menuPageRequest.value = page;
      await _wait(1.6);
      await capture('menu_$page');
    }
    game.menuPageRequest.value = 'home';
    await _wait(0.8);

    // 2) Bölümler: bot oynar; kart, nişan, vuruş, uçuş, sonuç ve gol kartı
    game.autoPlay = true;
    game.infiniteTries = true;
    final kisa = Uri.base.queryParameters['kisa'] == '1';
    for (final f in (kisa ? const [1, 10, 15] : floors)) {
      final id = f.toString().padLeft(2, '0');
      game.adminJump(f);
      await _gw(game, 0.7);
      await capture('b${id}_1_kart');
      // Kartın bitmesini ve nişan anını bekle.
      await _step(game, () => game.clock - game.floorIntroAt > 3.9 || game.phase != Phase.aiming);
      if (game.phase == Phase.aiming) await capture('b${id}_2_nisan');
      // Bot atış yapana dek bekle (kısa süre sonra), ilk kareyi al.
      await _step(game, () => game.phase == Phase.runUp);
      await _gw(game, 0.35);
      await capture('b${id}_3_vurus');
      await _step(game, () => game.phase == Phase.flying || game.phase == Phase.result);
      if (game.phase == Phase.flying) {
        await _gw(game, 0.4);
        await capture('b${id}_4_ucus');
      }
      if (await _step(game, () => game.phase == Phase.result)) {
        await _gw(game, 0.5);
        await capture('b${id}_5_sonuc');
        await _gw(game, 1.2);
        await capture('b${id}_6_kart');
      }
    }

    // 3) Günün Trolü ve ilk açılış rehberi
    game.autoPlay = false;
    game.startDaily();
    await _gw(game, 4.2);
    await capture('x_gunluk');
    game.dailyMode = false;
    game.autoPlay = false;
    game.tutorialActive = true;
    game.adminJump(1);
    await _gw(game, 1.6);
    await capture('x_ogretici');
    game.tutorialActive = false;

    // 4) Oyun bitti ekranı ve duraklatma menüsü
    game.autoPlay = false;
    game.adminJump(10);
    await _gw(game, 1.0);
    game.towerOverNow();
    await _gw(game, 0.9);
    await capture('x_oyun_bitti');
    await _gw(game, 2.8);
    game.openMenu();
    await _wait(1.6);
    await capture('x_duraklat_menu');

    await postPng('_bitti', size, const []);
  }
}
