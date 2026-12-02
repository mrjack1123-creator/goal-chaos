import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../game/inkick_game.dart';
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
  static const _pixelRatio = 1.5;

  static Future<void> capture(String name) async {
    // Görüntü alırken oyun zamanı durur; durumun çizilmesi için iki kare beklenir.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    await _capture(name);
  }

  static Future<void> _capture(String name) async {
    final b = key.currentContext?.findRenderObject();
    if (b is! RenderRepaintBoundary) return;
    final img = await b.toImage(pixelRatio: _pixelRatio);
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

  static Future<void> run(InkickGame game) async {
    try {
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
