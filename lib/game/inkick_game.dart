import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/text.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/painting.dart' show TextStyle, FontWeight, FontStyle, Shadow;

import '../physics/ball.dart';
import '../physics/body.dart';
import '../physics/auto_player.dart';
import '../ui/scale.dart';
import '../physics/camera.dart';
import '../physics/free_kick.dart';
import '../physics/keeper.dart' show CrocKeeper;
import '../physics/kicker.dart';
import '../physics/shot_fitter.dart';
import '../physics/tower.dart';
import '../physics/vec3.dart';
import '../render3d/renderer.dart';
import 'achievements.dart';
import 'hype_banner.dart';
import 'kits.dart';
import 'projector.dart';
import 'body_mesh.dart';
import 'scene3d.dart';
import 'scene_people.dart';
import 'scoring.dart';
import 'sketch.dart';
import 'stadium.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sound.dart';

enum Phase { aiming, runUp, flying, result }

/// Deneme sahnesi: çiz → vur → sonuç. Menüler ve bölümler sonraki adımlarda.
class InkickGame extends FlameGame {
  final _rng = math.Random();
  FreeKickSetup setup = FreeKickSetup.standard();
  Kit wallKit = Kit.samples.first;

  /// Rakip takımın kimliği: barajdaki oyuncular ve kaleci bu tohumdan üretilir.
  /// Aynı takım her maçta aynı kişilerle çıkar; takım değişince yüzler de değişir.
  int teamSeed = 1;
  late List<Look> wallLooks = _peopleFor(teamSeed, wallKit);
  late Look keeperLook = Look.person(teamSeed * 31 + 97, Kit.keeper, keeper: true);

  static List<Look> _peopleFor(int seed, Kit kit) =>
      [for (var i = 0; i < 6; i++) Look.person(seed * 31 + i, kit)];
  late Camera camera3d;

  /// Ana menü açıkken sahne bu kamerayla çizilir (şutçu önde, "kahraman" kadrajı).
  Camera? _menuCam;
  FreeKickSetup? _menuCamFor;
  Vector2? _menuCamSize;

  Camera get menuCam {
    if (_menuCam == null || !identical(_menuCamFor, setup) || _menuCamSize != size) {
      _menuCam = Camera.hero(setup, size.x, size.y);
      _menuCamFor = setup;
      _menuCamSize = size.clone();
    }
    return _menuCam!;
  }

  /// Çizimde kullanılan kamera: menüde kahraman kadrajı, oyunda normal kamera.
  Camera get viewCam => menuOpen ? menuCam : camera3d;

  /// Kayan kale şakası: kamera eski bakıştan yeniye kayarken [_slideFrom] doludur.
  Camera? _slideFrom, _slideTo;
  double _slideT = 1, _lastGoalX = 0;
  bool _camReady = false;
  bool get goalSliding => _slideFrom != null;

  /// Saatli atış şakası: nişan alma süresi (sn), geçen süre (eksi = kart gösterilirken bekleme).
  static const timedShotSeconds = 8.0;
  double aimTimer = 0, timeUpAt = -10;
  int _balloonSeen = 0;

  Phase phase = Phase.aiming;
  /// Frikiğin dünyası: vuruştan önce de yaşar (kaleci yaylanır, baraj nefes alır).
  late FlightSim pitch = FlightSim(setup);

  /// Şutu atan oyuncu (kamera kurulunca oluşur).
  late Kicker kicker;
  Shot? _pendingShot;
  int _postSeen = 0;

  /// Top tasarımları: goller biriktikçe yenileri açılır; en yenisi takılır.
  int ballDesign = 0;
  String? toast;
  double toastAt = -10;

  // ---- İstatistikler, başarılar, Günün Trolü (kayıtlı)
  int totalShots = 0, bestStreak = 0, topCorners = 0;
  final Set<String> achievements = {};
  int dailyStreak = 0, dailyLastDay = 0, dailyBestToday = 0, dailyBestEver = 0, dailyBestDay = 0;

  /// Günün Trolü koşusu sürüyor mu, kaçıncı bölümde (0'dan).
  bool dailyMode = false;
  int dailyLevel = 0;

  /// Oyun bitti kartının başlığı ve altyazısı (normal ve günlük koşuda farklı).
  String overTitle = 'GAME OVER!', overSub = '';
  double? _openMenuAt;

  /// Bugün Günün Trolü oynandı mı, serisi kaç gün (dün oynandıysa sürer).
  bool get dailyPlayedToday => dailyLastDay == Tower.dayKey();
  int get dailyStreakShown {
    final today = Tower.dayKey();
    if (dailyLastDay == today) return dailyStreak;
    final y = DateTime.now().subtract(const Duration(days: 1));
    return dailyLastDay == Tower.dayKey(y) ? dailyStreak : 0;
  }

  /// İlk açılış rehberi: oyuncu ilk atışını yapana dek ekranda canlı gösterim durur.
  /// Bitince `ogreticiBitti` kaydedilir (bir daha çıkmaz).
  bool tutorialSeen = false;
  bool tutorialActive = false;
  double tutorialDoneAt = -10;

  /// Akıllı ipucu: üst üste aynı tür kaçırış sayacı.
  int _wallStreak = 0, _saveStreak = 0;

  /// Vuruş yapıldıysa dünya, yapılmadıysa null.
  FlightSim? get sim => pitch.kicked ? pitch : null;

  /// Hazır insan modeliyle 3B oyuncular, top ve direkler (yüklenemezse null: eski çizim).
  ScenePeople? people;

  /// Çim ve zürafa postu dokuları (açılışta bir kez üretilir).
  Image? grass;
  Image? giraffeHide;
  final List<Offset> stroke = [];
  double _resultTimer = 0;

  /// Gol anındaki uçuş zamanı (file dalgalanması için).
  double? goalTime;

  int shots = 0;
  int goals = 0;

  /// Toplam puan, arka arkaya gol sayısı ve tribün coşkusu (0..1).
  int score = 0;

  /// Kalıcı ilerleme (cihazda saklanır): toplam gol, en iyi skor.
  int totalGoals = 0;
  int bestScore = 0;

  /// Menü açıkken sahne yaşar ama dokunma oyuna gitmez.
  bool menuOpen = true;
  int streak = 0;
  double hype = 0;
  Shot? _lastShot;

  /// Golün ya da heyecanlı anın tribüne verdiği geçici coşku (söner).
  double _burst = 0;

  /// Sahnedeki zaman (sn): figürlerin ve seyircinin hareketi için.
  double clock = 0;

  /// Seyircilerin o anki hareketliliği (0 sakin … 1 çılgın).
  double get crowdEnergy => math.min(1, 0.1 + 0.3 * hype + _burst);

  /// Adrenalin (0..1): iyi goller doldurur; dolunca sıradaki şut füze gibi gider.
  double adrenaline = 0;
  bool get adrenalineReady => adrenaline >= 1;

  /// Şu anki uçuş adrenalinli (hızlı) şut mu?
  bool powerShot = false;

  /// Kaçıncı frikik noktası (0'dan); Trol Kulesi'nde kat = spot + 1. Her 5. kat boss.
  int spot = 0;

  /// Trol Kulesi (tasarım 4.0): şu anki kat, bu kattaki deneme hakkı, en yüksek kat rekoru.
  int get floor => spot + 1;
  int attemptsLeft = 3;

  /// Bu bölümde atılan gol sayısı (iki top şakasında ikisi gerekir).
  int levelGoals = 0;
  int bestFloor = 1;

  /// Test menüsü: açıkken rekor, skor ve toplar kaydedilmez; denemeler sınırsız yapılabilir;
  /// şakalar elle seçilebilir (null: katın kendi şakaları).
  bool testMode = false;

  /// Ekran turu çalışırken kayıtlı ilerleme değişmez (lib/dev/tur.dart).
  bool tourMode = false;

  /// Ekran turu: görüntü alınırken oyun zamanı durur.
  bool tourFreeze = false;

  /// Ekran turu: ana menünün hangi sayfaya geçeceğini söyler (home, balls, howTo, guide, credits, admin).
  final ValueNotifier<String?> menuPageRequest = ValueNotifier(null);

  /// Ekran turu: oyun zamanını kare hızından bağımsız, sabit adımlarla [seconds] sn ilerletir.
  void tourAdvance(double seconds) {
    final n = (seconds * 60).round().clamp(1, 100000);
    for (var i = 0; i < n; i++) {
      _step(1 / 60);
    }
  }

  /// Ekran turu: oyunu hemen bitirir ("OYUN BİTTİ" ekranını göstermek için).
  void towerOverNow() => _towerOver();
  bool infiniteTries = false;
  Set<Prank>? testPranks;

  /// Şaka tanıtım katları ve boss adları (kurallar `Tower`da; şaka rehberi ve test menüsü bunları okur).
  static const prankIntro = Tower.prankIntro;
  static const bossNames = Tower.bossNames;

  /// Test menüsü: doğrudan [floor]. kata geç (şakaları elle seçmek için [pranks]).
  void adminJump(int floor, {Set<Prank>? pranks}) {
    testMode = true;
    testPranks = pranks;
    spot = floor - 2;
    streak = 0;
    _runSeed = _rng.nextInt(1 << 20);
    _nextKick(newSpot: true);
    closeMenu();
  }

  /// Test modundan çık: normal kule 1. kattan başlar.
  void adminExit() {
    testMode = false;
    infiniteTries = false;
    testPranks = null;
    spot = -1;
    streak = 0;
    _nextKick(newSpot: true);
  }

  /// Test menüsü: bütün ilerlemeyi sıfırlar (skor, gol, kat, ipuçları, toplar).
  Future<void> adminResetProgress() async {
    totalGoals = 0;
    bestScore = 0;
    bestFloor = 1;
    ballDesign = 0;
    giraffeHintSeen = bearHintSeen = crocHintSeen = lizardHintSeen = trollHintSeen = false;
    _unlockedSeen = 0;
    await saveProgress();
  }

  /// Bir deneme hakkını harcar; hak kaldıysa true.
  bool _useAttempt() {
    if (infiniteTries) return true;
    return --attemptsLeft > 0;
  }

  /// Kule bitti yazısının başladığı an (−10: yok) ve o koşuda ulaşılan kat.
  double towerOverAt = -10;
  int towerOverFloor = 0;

  /// Yeni katın şaka kartının başladığı an.
  double floorIntroAt = -10;

  /// Her kule koşusu farklı şaka birleşimleri getirsin.
  int _runSeed = 1;
  /// Boss'un giriş sesi (kükreme, tıslama, homurtu…).
  String get bossIntroSound => setup.trollKeeper
      ? 'growl'
      : setup.bearKeeper
          ? 'roar'
          : setup.crocKeeper
              ? 'hiss'
              : setup.lizardWall
                  ? 'chatter'
                  : 'snort';

  /// Boss gol yiyince çalan komik ses (inleme, çene çarpması, tepinme…).
  String get bossConcedeSound => setup.trollKeeper
      ? 'stomp'
      : setup.bearKeeper
          ? 'groan'
          : setup.crocKeeper
              ? 'snap'
              : setup.lizardWall
                  ? 'hiss'
                  : 'snort';

  bool get bossKick => setup.hasGiraffe || setup.bearKeeper || setup.crocKeeper || setup.lizardWall || setup.trollKeeper;
  double bossIntroAt = -10;

  /// Zürafa ipucu kartı daha önce gösterildi mi (yalnızca ilk karşılaşmada çıkar; cihazda saklanır).
  bool giraffeHintSeen = false, bearHintSeen = false, crocHintSeen = false, lizardHintSeen = false;
  bool trollHintSeen = false;

  /// Bu boss girişinde ipucu kartı gösterilsin mi?
  bool showBossHint = false;

  /// Ekran sarsıntısının şiddeti (piksel); hızla söner.
  double shake = 0;

  /// Yayın kamerası: top kaleye giderken ekran kaleye doğru yakınlaşır.
  double zoom = 1;
  Offset zoomFocus = Offset.zero;

  /// Odak noktasının ekranda taşındığı yer (kale ekranın ortasına doğru gelir).
  Offset zoomTarget = Offset.zero;

  /// Ağır çekim: top kalenin önüne gelince dünya yavaşlar.
  double timeScale = 1;
  double _slowHold = 0;

  /// Ayna ekran / yatık kamera şakaları: dünya çizimi ekranın ortasından çevrilir (menü açıkken değil).
  bool get _mirrored => !menuOpen && setup.pranks.contains(Prank.mirrorScreen);
  double get _tilt => !menuOpen && setup.pranks.contains(Prank.tiltCam) ? 0.105 : 0;

  /// Yatık kamerada köşeler boş kalmasın diye hafif büyütme.
  static const _tiltScale = 1.22;

  /// Dünya çizimlerine şaka dönüşümünü ve yakınlaştırmayı uygular (arayüz hariç).
  void applyZoom(Canvas c) {
    if (_mirrored || _tilt != 0) {
      c.translate(size.x / 2, size.y / 2);
      if (_mirrored) c.scale(-1, 1);
      if (_tilt != 0) {
        c.rotate(_tilt);
        c.scale(_tiltScale);
      }
      c.translate(-size.x / 2, -size.y / 2);
    }
    if ((zoom - 1).abs() < 1e-3 && (zoomTarget - zoomFocus).distance < 0.5) return;
    c.translate(zoomTarget.dx, zoomTarget.dy);
    c.scale(zoom);
    c.translate(-zoomFocus.dx, -zoomFocus.dy);
  }

  /// Dünya ekran noktasının şaka dönüşümünden sonraki (görünen) yeri.
  Offset viewed(Offset p) {
    if (!_mirrored && _tilt == 0) return p;
    var q = p - Offset(size.x / 2, size.y / 2);
    if (_tilt != 0) {
      final k = _tiltScale, c = math.cos(_tilt), sn = math.sin(_tilt);
      q = Offset((q.dx * c - q.dy * sn) * k, (q.dx * sn + q.dy * c) * k);
    }
    if (_mirrored) q = Offset(-q.dx, q.dy);
    return q + Offset(size.x / 2, size.y / 2);
  }

  /// Ekrandaki (görünen) bir noktanın dünya ekran karşılığı: dokunuş için.
  Offset unview(Offset p) {
    if (!_mirrored && _tilt == 0) return p;
    var q = p - Offset(size.x / 2, size.y / 2);
    if (_mirrored) q = Offset(-q.dx, q.dy);
    if (_tilt != 0) {
      final k = _tiltScale, c = math.cos(-_tilt), sn = math.sin(-_tilt);
      q = Offset((q.dx * c - q.dy * sn) / k, (q.dx * sn + q.dy * c) / k);
    }
    return q + Offset(size.x / 2, size.y / 2);
  }

  /// Dünyadaki bir ekran noktasının yakınlaştırmadan ve şaka dönüşümünden sonraki yeri.
  Offset zoomed(Offset p) => viewed(zoomTarget + (p - zoomFocus) * zoom);

  late final Celebration celebration;
  late final HypeBanner banner;

  @override
  Color backgroundColor() => const Color(0xFF2E7BD6);

  @override
  Future<void> onLoad() async {
    grass = await makeGrassTexture();
    await _loadProgress();
    await Sound.load();
    giraffeHide = await makeGiraffeTexture();
    BodyMesh.warmUp();
    // Adres sonuna ?eski=1 eklenirse eski (kapsül) çizimle açılır: karşılaştırma için.
    if (!(kIsWeb && Uri.base.queryParameters['eski'] == '1')) {
      try {
        people = await ScenePeople.load();
        _preparePeople();
      } catch (e) {
        people = null; // bu cihazda 3B çizim yok: eski çizim
      }
    }
    // Geliştirme: ?boss=1 zürafa, 2 ayı, 3 timsah, 4 kertenkeleler, 5 trol: oyun doğrudan o boss'la açılır.
    // Geliştirme: ?kat=N ile kule N. kattan başlar.
    final katParam = kIsWeb ? int.tryParse(Uri.base.queryParameters['kat'] ?? '') : null;
    if (katParam != null && katParam > 1) {
      testMode = true;
      spot = katParam - 2;
      _nextKick(newSpot: true);
    }
    final bossParam = kIsWeb ? Uri.base.queryParameters['boss'] : null;
    if (const ['1', '2', '3', '4', '5'].contains(bossParam)) {
      testMode = true;
      spot = switch (bossParam) { '1' => 3, '4' => 8, '3' => 13, '5' => 23, _ => 18 }; // zürafa, kertenkele, timsah, trol, ayı
      _nextKick(newSpot: true);
    }
    // Geliştirme: ?bot=1 ile bot oynar (test modu açılır, menü kapanır).
    if (kIsWeb && Uri.base.queryParameters['bot'] == '1') {
      testMode = true;
      autoPlay = true;
      closeMenu();
    }
    add(StadiumBackdrop());
    add(PitchView());
    add(celebration = Celebration());
    add(Hud());
    add(banner = HypeBanner());
  }

  /// Oyuncuların dokularını arka planda hazırlar (hazır olana dek eski çizim görünür).
  void _preparePeople() {
    final p = people;
    if (p == null) return;
    p.prepare('kicker', Look.kickerLook, texSize: 1024, number: 10);
    p.prepare('keeper', keeperLook, number: 1);
    p.prepare('keeper2', keeperLook, number: 1);
    const wallNumbers = [4, 6, 8, 5, 3, 14];
    for (var i = 0; i < wallLooks.length; i++) {
      p.prepare('wall$i', wallLooks[i], number: wallNumbers[i % wallNumbers.length]);
    }
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    camera3d = Camera.forSetup(setup, size.x, size.y);
    _slideFrom = null;
    _camReady = true;
    if (phase == Phase.aiming) kicker = _makeKicker();
  }

  Kicker _makeKicker() => Kicker(
        ball: Vec3(setup.ballX, 0, 0),
        right: Vec3(camera3d.cosYaw, 0, -camera3d.sinYaw),
        forward: Vec3(camera3d.sinYaw, 0, camera3d.cosYaw),
      );

  Offset get ballScreen => camera3d.project(sim?.ball.pos ?? setup.ballStart);

  void shoot() {
    if (goalSliding) {
      stroke.clear();
      return;
    }
    final power = adrenalineReady;
    var shot = ShotFitter(setup, camera3d).fit(stroke, power: power);
    // Ters falso şakası: çizilen falso ters döner, top öbür yana kıvrılır.
    if (shot != null && setup.pranks.contains(Prank.reverseSpin)) shot = Shot(shot.velocity, -shot.sideSpin);
    if (shot == null) {
      stroke.clear();
      return;
    }
    _startShot(shot, power);
  }

  /// Test menüsü: bot kendi oynar (her durumu izlemek için). Test modunu açar.
  bool autoPlay = false;
  double _autoWait = 0;

  void _autoPlayTick(double dt) {
    if (!autoPlay || phase != Phase.aiming || menuOpen || goalSliding || _pendingShot != null) return;
    _autoWait += dt;
    // Kart ve boss girişi okunsun diye yeni katta daha uzun bekler.
    if (_autoWait < (aimTimer < -1 ? 4.6 : 1.4)) return;
    _autoWait = 0;
    _startShot(AutoPlayer.pick(setup, pitch, _rng, 0.5), false);
  }

  void _startShot(Shot shot, bool power) {
    if (!testMode && !tourMode && !autoPlay) totalShots++;
    if (tutorialActive) {
      tutorialActive = false;
      tutorialSeen = true;
      tutorialDoneAt = clock;
      saveProgress();
    }
    // Önce şutçu koşar; top, ayağı değdiği anda yola çıkar.
    _pendingShot = shot;
    _lastShot = shot;
    powerShot = power;
    if (power) adrenaline = 0;
    goalTime = null;
    phase = Phase.runUp;
    kicker.startRun();
    shots++;
  }

  void _nextKick({required bool newSpot}) {
    if (newSpot) {
      spot++;
      setup = dailyMode
          ? Tower.dailySetup(Tower.dayKey(), dailyLevel)
          : Tower.setupFor(floor, _rng, runSeed: _runSeed, testPranks: testPranks);
      final boss = bossKick;
      attemptsLeft = 3;
      levelGoals = 0;
      // Ulaşılan en yüksek bölüm hemen saklanır (şaka rehberi buna göre açılır).
      if (!testMode && !dailyMode && floor > bestFloor) {
        bestFloor = floor;
        saveProgress();
      }
      _floorAchievements();
      if (setup.pranks.isNotEmpty) floorIntroAt = clock;
      if (boss) {
        bossIntroAt = clock;
        if (!menuOpen) Sound.play(bossIntroSound);
        showBossHint = setup.trollKeeper
            ? !trollHintSeen
            : setup.lizardWall
            ? !lizardHintSeen
            : (setup.crocKeeper ? !crocHintSeen : (setup.bearKeeper ? !bearHintSeen : !giraffeHintSeen));
        if (showBossHint) {
          if (setup.trollKeeper) {
            trollHintSeen = true;
          } else if (setup.lizardWall) {
            lizardHintSeen = true;
          } else if (setup.crocKeeper) {
            crocHintSeen = true;
          } else if (setup.bearKeeper) {
            bearHintSeen = true;
          } else {
            giraffeHintSeen = true;
          }
          saveProgress();
        }
      }
      wallKit = Kit.samples[_rng.nextInt(Kit.samples.length)];
      teamSeed = 1 + _rng.nextInt(1 << 20);
      wallLooks = _peopleFor(teamSeed, wallKit);
      keeperLook = Look.person(teamSeed * 31 + 97, Kit.keeper, keeper: true);
      _preparePeople();
      camera3d = Camera.forSetup(setup, size.x, size.y);
    }
    // Kayan kale: kale her atıştan önce yer değiştirir; kamera da yeni yere kayar.
    if (setup.pranks.contains(Prank.slidingGoal)) {
      final from = camera3d;
      setup = setup.withGoalX(Tower.slideGoalX(_rng, _lastGoalX));
      _lastGoalX = setup.goalX;
      camera3d = Camera.forSetup(setup, size.x, size.y);
      if (_camReady) {
        _slideFrom = from;
        _slideTo = camera3d;
        _slideT = 0;
        camera3d = from;
      }
    } else {
      _lastGoalX = 0;
      if (setup.goalX != 0) setup = setup.withGoalX(0);
      _slideFrom = null;
    }
    pitch = FlightSim(setup);
    _autoWait = 0;
    _balloonSeen = 0;
    aimTimer = newSpot ? -3.6 : -0.4;
    kicker = _makeKicker();
    _slowHold = 0;
    timeScale = 1;
    _pendingShot = null;
    _postSeen = 0;
    goalTime = null;
    stroke.clear();
    phase = Phase.aiming;
  }

  @override
  // ignore: must_call_super
  void update(double dt) {
    if (tourFreeze) return;
    if (tourMode && dt > 0.04) {
      // Ekran turu: tarayıcı sekmesi arka planda seyrek kare üretse de oyun zamanı gerçek hızda ilerler.
      final n = (dt / 0.02).ceil().clamp(1, 100);
      for (var i = 0; i < n; i++) {
        _step(dt / n);
      }
      return;
    }
    _step(dt);
  }

  void _step(double dt) {
    // Duraklatma: menü atış sırasında açıldıysa her şey durur (top, oyuncular, efektler).
    // Nişan alırken açılan menüde sahne arkada yaşamaya devam eder.
    if (menuOpen && phase != Phase.aiming) return;
    super.update(dt);
    clock += dt;
    if (_openMenuAt != null && clock >= _openMenuAt!) {
      _openMenuAt = null;
      openMenu();
    }
    Sound.crowd(crowdEnergy);
    shake = math.max(0, shake - dt * 30);
    _burst = math.max(0, _burst - dt * 0.22);
    final sf = _slideFrom;
    if (sf != null) {
      _slideT += dt / 1.0;
      final t = _slideT.clamp(0.0, 1.0);
      final e = t * t * (3 - 2 * t);
      camera3d = Camera.lerp(sf, _slideTo!, e);
      if (_slideT >= 1) {
        camera3d = _slideTo!;
        _slideFrom = null;
      }
      if (phase == Phase.aiming) kicker = _makeKicker();
    }
    // Saatli atış: süre dolarsa atış hakkı yanar.
    if (setup.pranks.contains(Prank.timedShot) && phase == Phase.aiming && !menuOpen && !goalSliding) {
      aimTimer += dt;
      if (aimTimer >= timedShotSeconds) _timeUp();
    }
    _autoPlayTick(dt);
    _updateCamera(dt);
    final step = math.min(dt, 0.1) * timeScale;
    pitch.advance(step);
    if (kicker.advance(step, clock) && _pendingShot != null) {
      // Ayak topa değdi: top yola çıkar.
      pitch.kick(_pendingShot!);
      _pendingShot = null;
      phase = Phase.flying;
      shake = powerShot ? 9 : 2.5;
      Sound.play('kick', volume: powerShot ? 1 : 0.85);
    }
    final s = pitch;
    if (!s.kicked) return;
    // Direğe çarpma: kıvılcım, sarsıntı, tribünde "Ooo!".
    while (_postSeen < s.postHits.length) {
      final hit = s.postHits[_postSeen++];
      celebration.sparks(zoomed(camera3d.project(hit.at)));
      shake = math.max(shake, 3 + hit.speed * 0.25);
      _burst = math.max(_burst, 0.4);
      Sound.play('post', volume: 0.4 + hit.speed * 0.03);
      Sound.play('ooh', volume: 0.8);
    }
    // Balon patladı: konfeti ve ses.
    while (_balloonSeen < s.balloonPops.length) {
      final at = s.balloonPops[_balloonSeen++];
      celebration.sparks(zoomed(camera3d.project(at)));
      Sound.play('snap', volume: 0.7);
    }
    if (phase == Phase.flying) {
      // Top kaleye yaklaşırken tribün heyecanlanır.
      if (s.ball.pos.z > setup.distance * 0.6) _burst = math.max(_burst, 0.15);
      if (s.outcome != null) _onOutcome(s);
    } else if (phase == Phase.result) {
      _resultTimer += dt;
      final wait = s.outcome == Outcome.goal ? HypeBanner.duration : 2.2;
      if (_resultTimer > wait) {
        if (s.outcome == Outcome.goal && levelGoals < setup.goalsNeeded) {
          // İki top: ilk gol hak harcamaz; aynı pozisyonda ikinci top atılır.
          _nextKick(newSpot: false);
        } else if (s.outcome == Outcome.goal) {
          if (dailyMode) {
            dailyLevel++;
            if (dailyLevel >= Tower.dailyLevels) {
              _dailyFinish(true);
            } else {
              _nextKick(newSpot: true);
            }
          } else {
            _nextKick(newSpot: true);
          }
        } else if (!_useAttempt()) {
          _towerOver();
        } else {
          _nextKick(newSpot: false);
        }
      }
    }
  }

  /// Saatli atışta süre doldu: atış hakkı yanar.
  void _timeUp() {
    timeUpAt = clock;
    streak = 0;
    hype *= 0.6;
    Sound.play('whistle', volume: 0.7);
    if (!_useAttempt()) {
      _towerOver();
    } else {
      _nextKick(newSpot: false);
    }
  }

  /// Üç deneme de kaçtı: kule biter. Rekor saklanır, kule 1. kattan yeniden başlar.
  void _towerOver() {
    if (dailyMode) {
      _dailyFinish(false);
      return;
    }
    overTitle = 'GAME OVER!';
    overSub = 'LEVEL $floor REACHED  ·  BEST: LEVEL ${math.max(bestFloor, floor)}';
    towerOverFloor = floor;
    towerOverAt = clock;
    if (!testMode && floor > bestFloor) bestFloor = floor;
    saveProgress();
    spot = -1;
    streak = 0;
    _runSeed = _rng.nextInt(1 << 20);
    _nextKick(newSpot: true);
  }

  void _onOutcome(FlightSim s) {
    phase = Phase.result;
    _resultTimer = 0;
    kicker.react(happy: s.outcome == Outcome.goal);
    if (s.outcome == Outcome.goal) {
      Sound.play('net');
      Sound.play('cheer', volume: 0.6 + 0.4 * math.min(1, crowdEnergy));
      goals++;
      levelGoals++;
      _wallStreak = _saveStreak = 0;
      if (!testMode) totalGoals++;
      _checkUnlock();
      streak++;
      goalTime = s.time;
      _goalAchievements(s);
      final report = Scoring.goalReport(sim: s, shot: _lastShot!, streak: streak);
      score += report.total;
      if (!testMode && score > bestScore) bestScore = score;
      saveProgress();
      final before = hype;
      hype = math.min(1, hype + Scoring.hypeGain(report.total));
      // Güzel gol → daha çılgın tribün.
      _burst = 0.55 + 0.45 * math.min(1, report.total / 450);
      banner.show(report, hypeFrom: before, hypeTo: hype);
      adrenaline = math.min(1, adrenaline + Scoring.adrenalineGain(report.total));
      shake = (s.topCorner || bossKick || powerShot) ? 14 : 8;
      celebration.goal(big: s.topCorner || streak >= 3 || bossKick);
      if (bossKick) Sound.play(bossConcedeSound, volume: 0.9);
    } else {
      streak = 0;
      hype *= 0.6;
      _hintAfterMiss(s.outcome);
      if (s.outcome == Outcome.post) _burst = 0.45; // "Ooo!" — kıl payı
      if (s.outcome == Outcome.saved) Sound.play('glove', volume: s.caught ? 0.9 : 1);
      if (s.outcome == Outcome.wall) Sound.play('glove', volume: 0.6);
      if (s.outcome == Outcome.miss) Sound.play('ooh', volume: 0.6);
    }
  }

  /// Başarıyı açar (yalnızca gerçek oyunda): kısa bir bildirim gösterir ve kaydeder.
  void _unlock(String id) {
    if (testMode || tourMode || autoPlay || achievements.contains(id)) return;
    final a = achievementList.where((e) => e.id == id);
    if (a.isEmpty) return;
    achievements.add(id);
    toast = 'ACHIEVEMENT: ${a.first.title}';
    toastAt = clock;
    Sound.play('pling', volume: 0.7);
    saveProgress();
  }

  /// Gol sonrası başarı ve istatistik denetimi.
  void _goalAchievements(FlightSim s) {
    if (testMode || tourMode || autoPlay) return;
    if (streak > bestStreak) bestStreak = streak;
    if (s.topCorner) topCorners++;
    _unlock('ilk_gol');
    if (s.topCorner) _unlock('doksan');
    if (s.offThePost) _unlock('direk');
    if (streak >= 3) _unlock('seri3');
    if (streak >= 5) _unlock('seri5');
    if (totalGoals >= 50) _unlock('gol50');
    if (totalGoals >= 100) _unlock('gol100');
    if (!dailyMode && bossKick) {
      final id = bossAchievement[floor];
      if (id != null) _unlock(id);
    }
  }

  /// Bölüme ulaşma başarıları.
  void _floorAchievements() {
    if (dailyMode) return;
    for (final e in const {5: 'bolum5', 10: 'bolum10', 20: 'bolum20', 25: 'bolum25'}.entries) {
      if (floor >= e.key) _unlock(e.value);
    }
  }

  // ---- Günün Trolü

  /// Günün Trolü koşusunu başlatır (menüden).
  void startDaily() {
    dailyMode = true;
    dailyLevel = 0;
    testMode = false;
    infiniteTries = false;
    autoPlay = false;
    testPranks = null;
    spot = -1;
    streak = 0;
    _nextKick(newSpot: true);
    closeMenu();
  }

  /// Koşu bitti: sonuç kaydedilir, kart gösterilir, kısa süre sonra menü açılır.
  void _dailyFinish(bool completed) {
    final levels = completed ? Tower.dailyLevels : dailyLevel;
    final today = Tower.dayKey();
    if (!testMode && !tourMode) {
      if (dailyLastDay != today) {
        final y = DateTime.now().subtract(const Duration(days: 1));
        dailyStreak = dailyLastDay == Tower.dayKey(y) ? dailyStreak + 1 : 1;
        dailyLastDay = today;
        dailyBestToday = 0;
      }
      dailyBestDay = today;
      if (levels > dailyBestToday) dailyBestToday = levels;
      if (levels > dailyBestEver) dailyBestEver = levels;
      _unlock('gunluk_ilk');
      if (completed) _unlock('gunluk_tam');
      if (dailyStreak >= 3) _unlock('gunluk_seri3');
      saveProgress();
    }
    overTitle = completed ? 'DAILY CHAOS COMPLETE!' : 'DAILY CHAOS OVER';
    overSub = '$levels / ${Tower.dailyLevels} LEVELS  ·  STREAK: $dailyStreak DAYS';
    towerOverAt = clock;
    _openMenuAt = clock + 3.3;
    dailyMode = false;
    spot = -1;
    streak = 0;
    _runSeed = _rng.nextInt(1 << 20);
    _nextKick(newSpot: true);
  }

  /// Akıllı ipucu: üst üste iki kez barajdan ya da kaleciden dönerse kısa bir öneri gösterir.
  void _hintAfterMiss(Outcome? o) {
    if (o == Outcome.wall) {
      _wallStreak++;
      _saveStreak = 0;
    } else if (o == Outcome.saved) {
      _saveStreak++;
      _wallStreak = 0;
    } else {
      _wallStreak = _saveStreak = 0;
    }
    if (_wallStreak >= 2) {
      toast = 'TIP: End your line higher to clear the wall';
      toastAt = clock;
      _wallStreak = 0;
    } else if (_saveStreak >= 2) {
      toast = 'TIP: Curve the ball toward the corners to fool the keeper';
      toastAt = clock;
      _saveStreak = 0;
    }
  }

  /// Kamera: top uçarken kaleye doğru yakınlaşır (kaleci ve file büyür), top
  /// kalenin önüne gelince ağır çekim; sonuçtan sonra normale döner.
  void _updateCamera(double dt) {
    final d = setup.distance;
    final goalMouth = camera3d.project(Vec3(setup.goalX, 1.1, d));
    var target = 1.0;
    var focus = Offset(size.x / 2, size.y / 2);
    var place = focus;
    if (pitch.kicked && phase != Phase.aiming) {
      final p = (pitch.ball.pos.z / d).clamp(0.0, 1.0);
      final e = p * p * (3 - 2 * p);
      target = 1 + 0.6 * e;
      focus = goalMouth;
      // Kale ağzı ekranın %36 yüksekliğine doğru taşınır.
      place = Offset.lerp(goalMouth, Offset(size.x / 2, size.y * 0.3), e)!;
      // Ağır çekim: top kale ağzının 2 m önündeyken ve kaleye doğru giderken.
      final b = pitch.ball.pos;
      final near = b.z > d - 2.2 && b.z < d + 1.5 &&
          (b.x - setup.goalX).abs() < setup.goalHW + 0.8 && b.y < FreeKickSetup.goalHeight + 0.8;
      if (near && pitch.outcome == null) _slowHold = 0.5;
    }
    if (pitch.outcome != null) _slowHold -= dt;
    final slow = _slowHold > 0 && pitch.kicked;
    timeScale += ((slow ? 0.3 : 1.0) - timeScale) * math.min(1, dt * 10);
    zoom += (target - zoom) * math.min(1, dt * (phase == Phase.aiming ? 8 : 3));
    if (phase == Phase.aiming) {
      zoomFocus = focus;
      zoomTarget = Offset.lerp(zoomTarget == Offset.zero ? focus : zoomTarget, focus, math.min(1, dt * 8))!;
    } else {
      zoomFocus = focus;
      zoomTarget = Offset.lerp(zoomTarget == Offset.zero ? focus : zoomTarget, place, math.min(1, dt * 4))!;
    }
  }

  int _unlockedSeen = 0;
  bool _seenUnlock(int i) => i <= _unlockedSeen;

  bool ballUnlocked(int i) => totalGoals >= BallDesign.all[i].unlockGoals;

  /// Açık top sayısı (menü karosunda gösterilir).
  int get ballsOpen => [for (var i = 0; i < BallDesign.all.length; i++) if (ballUnlocked(i)) i].length;

  void selectBall(int i) {
    if (!ballUnlocked(i)) return;
    ballDesign = i;
    saveProgress();
  }

  Future<void> _loadProgress() async {
    try {
      final p = await SharedPreferences.getInstance();
      totalGoals = p.getInt('totalGoals') ?? 0;
      bestScore = p.getInt('bestScore') ?? 0;
      ballDesign = (p.getInt('ballDesign') ?? 0).clamp(0, BallDesign.all.length - 1);
      if (!ballUnlocked(ballDesign)) ballDesign = 0;
      Sound.muted = p.getBool('muted') ?? false;
      giraffeHintSeen = p.getBool('ipucuZurafa') ?? false;
      bearHintSeen = p.getBool('ipucuAyi') ?? false;
      crocHintSeen = p.getBool('ipucuTimsah') ?? false;
      lizardHintSeen = p.getBool('ipucuKertenkele') ?? false;
      trollHintSeen = p.getBool('ipucuTrol') ?? false;
      bestFloor = p.getInt('enYuksekKat') ?? 1;
      tutorialSeen = p.getBool('ogreticiBitti') ?? false;
      totalShots = p.getInt('istSut') ?? 0;
      bestStreak = p.getInt('istSeri') ?? 0;
      topCorners = p.getInt('istDoksan') ?? 0;
      achievements
        ..clear()
        ..addAll(p.getStringList('basarilar') ?? const []);
      dailyStreak = p.getInt('gunSeri') ?? 0;
      dailyLastDay = p.getInt('gunSon') ?? 0;
      dailyBestEver = p.getInt('gunEn') ?? 0;
      dailyBestDay = p.getInt('gunEnGun') ?? 0;
      dailyBestToday = dailyBestDay == Tower.dayKey() ? (p.getInt('gunBugun') ?? 0) : 0;
      // Ekran turunda ve test modunda rehber çıkmaz (`?ogretici=1` ile zorlanabilir).
      tutorialActive = !tutorialSeen && !tourMode && !(kIsWeb && Uri.base.queryParameters['kat'] != null) ||
          (kIsWeb && Uri.base.queryParameters['ogretici'] == '1');
    } catch (_) {}
    for (var i = 0; i < BallDesign.all.length; i++) {
      if (ballUnlocked(i)) _unlockedSeen = i;
    }
  }

  Future<void> saveProgress() async {
    if (tourMode) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt('totalGoals', totalGoals);
      await p.setInt('bestScore', bestScore);
      await p.setInt('ballDesign', ballDesign);
      await p.setBool('muted', Sound.muted);
      await p.setBool('ipucuZurafa', giraffeHintSeen);
      await p.setBool('ipucuAyi', bearHintSeen);
      await p.setBool('ipucuTimsah', crocHintSeen);
      await p.setBool('ipucuKertenkele', lizardHintSeen);
      await p.setBool('ipucuTrol', trollHintSeen);
      await p.setInt('enYuksekKat', bestFloor);
      await p.setBool('ogreticiBitti', tutorialSeen);
      await p.setInt('istSut', totalShots);
      await p.setInt('istSeri', bestStreak);
      await p.setInt('istDoksan', topCorners);
      await p.setStringList('basarilar', achievements.toList());
      await p.setInt('gunSeri', dailyStreak);
      await p.setInt('gunSon', dailyLastDay);
      await p.setInt('gunEn', dailyBestEver);
      await p.setInt('gunEnGun', dailyBestDay);
      await p.setInt('gunBugun', dailyBestToday);
    } catch (_) {}
  }

  void openMenu() {
    menuOpen = true;
    Sound.setMusic('muzik_menu', 0.38);
    overlays.remove('pause');
    overlays.add('menu');
  }

  void closeMenu() {
    menuOpen = false;
    Sound.setMusic('muzik_oyun', 0.16);
    overlays.remove('menu');
    overlays.add('pause');
    // Boss girişi menü kapalıyken başlasın (menünün arkasında kaybolmasın).
    if (bossKick && phase == Phase.aiming && (shots == 0 || clock - bossIntroAt < 5)) {
      bossIntroAt = clock;
      Sound.play(bossIntroSound);
    }
    if (phase == Phase.aiming && setup.pranks.isNotEmpty && (shots == 0 || clock - floorIntroAt < 5)) {
      floorIntroAt = clock;
    }
    Sound.unlock();
  }

  /// Yeni top tasarımı açıldıysa takar ve haber verir.
  void _checkUnlock() {
    for (var i = BallDesign.all.length - 1; i > ballDesign; i--) {
      if (totalGoals >= BallDesign.all[i].unlockGoals && !_seenUnlock(i)) {
        ballDesign = i;
        toast = 'NEW BALL: ${BallDesign.all[i].name.toUpperCase()}';
        toastAt = clock;
        Sound.play('pling');
        _unlockedSeen = i;
        break;
      }
    }
  }

  double get resultTime => phase == Phase.result ? _resultTimer : 0;

  @override
  void render(Canvas canvas) {
    if (shake <= 0.05) return super.render(canvas);
    // Sarsıntı: hızlı, rastgele ama yumuşak titreşim.
    final dx = math.sin(clock * 83) * shake, dy = math.cos(clock * 71) * shake * 0.7;
    canvas.save();
    canvas.translate(dx, dy);
    super.render(canvas);
    canvas.restore();
  }
}

/// Kale, file, kaleci, baraj, top, iz ve çizilen eğri. Dokunmayı da bu alır.
class PitchView extends PositionComponent
    with DragCallbacks, HasGameReference<InkickGame> {
  bool _drawing = false;

  Camera get cam => game.viewCam;
  FreeKickSetup get setup => game.setup;

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    this.size = size;
  }

  // ---------- Dokunma ----------

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    Sound.unlock(); // tarayıcı sesi ancak ilk dokunuşta açar
    if (game.phase != Phase.aiming || game.menuOpen) return;
    final p = game.unview(event.localPosition.toOffset());
    final ball = game.ballScreen;
    final r = setup.ballRadius * cam.pixelsPerMeter(setup.ballStart);
    // Çizgi topun üstünden ya da hemen yanından başlamalı.
    if ((p - ball).distance > r + 40) return;
    _drawing = true;
    game.stroke
      ..clear()
      ..add(p);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (!_drawing) return;
    final p = game.unview(event.localEndPosition.toOffset());
    if ((p - game.stroke.last).distance > 4) game.stroke.add(p);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (!_drawing) return;
    _drawing = false;
    game.shoot();
  }

  // ---------- Çizim ----------

  /// Kalıcı çizici: tamponları bir kez büyür, her karede yeniden ayrılmaz (takılma olmasın).
  Renderer3D? _r3;

  @override
  void render(Canvas canvas) {
    final pr = Projector(cam);
    final w = game.pitch;
    // Görünmez kaleci şakası: kaleci gol ya da kurtarışa dek çizilmez.
    final hideKeeper = setup.pranks.contains(Prank.invisibleKeeper) && w.outcome == null;
    final rubber = setup.pranks.contains(Prank.rubberPosts);
    final r3 = (_r3 != null && identical(_r3!.cam, cam)) ? _r3! : (_r3 = Renderer3D(cam));

    // 1) Güneşin yere düşürdüğü gölgeler (hepsi tek yolda: üst üste binince koyulaşmaz).
    // Hepsi aynı yönde dolanan çokgenler: tek yolda birleşir, tek bulanıklıkla çizilir.
    canvas.save();
    game.applyZoom(canvas);
    final shadow = Path();
    for (final b in [
      ...w.posts,
      if (!hideKeeper) ...w.keeper.body.bones,
      if (w.twin != null && !hideKeeper) ...w.twin!.body.bones,
      ...game.kicker.body.bones,
      for (final p in w.wall) ...p.bones,
    ]) {
      if (b.cosmetic) continue;
      r3.addShadow(shadow, b.a, b.b, b.r, b.rb);
    }
    r3.addShadow(shadow, w.ball.pos, w.ball.pos, setup.ballRadius);
    canvas.drawPath(shadow, Paint()
      ..color = const Color(0x66281046)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6));

    // 2) File ve iz.
    _drawNet(canvas, pr);
    _drawTrail(canvas, pr);

    // 3) 3B modeller: direkler, kaleci, baraj, top. Hepsi birlikte derinliğe göre sıralanır.
    // Hazır modeller (people) varsa insanlar, top ve direkler 3B sahnede çizilir; kişinin
    // dokusu henüz hazır değilse o kişi eski çizimle görünür.
    final people = game.people;
    final posts = [for (var i = 0; i < w.posts.length; i++) _wobbled(w, i)];
    final fire = game.adrenalineReady || (game.powerShot && game.phase == Phase.flying);
    void human(String slot, List<Bone> bones, Look look) {
      if (people == null || !people.show(slot, bones)) drawHuman(r3, bones, look);
    }

    if (people == null) drawPosts(r3, posts, color: rubber ? const Color(0xFFFF5A9E) : const Color(0xFFF4F6F8));
    final kp = w.keeper;
    if (kp is CrocKeeper) {
      if (people == null || !people.croc(kp.pelvis, kp.dir, kp.lift, kp.mouth, math.sin(game.clock * 1.1))) {
        for (final b in kp.body.bones) {
          r3.capsule(b.a, b.b, b.r, null, color: const Color(0xFF4E6B3A), gloss: 0.3);
        }
      }
    } else if (setup.trollKeeper) {
      if (people == null || !people.troll(w.keeper.body.bones)) drawHuman(r3, w.keeper.body.bones, game.keeperLook);
    } else if (setup.bearKeeper) {
      if (people == null || !people.bear(w.keeper.body.bones)) drawHuman(r3, w.keeper.body.bones, game.keeperLook);
    } else if (!hideKeeper) {
      human('keeper', w.keeper.body.bones, game.keeperLook);
      // İkiz kaleci: aynı formada, aynı kişi gibi.
      if (w.twin != null) human('keeper2', w.twin!.body.bones, game.keeperLook);
    }
    human('kicker', game.kicker.body.bones, Look.kickerLook);
    for (var i = 0; i < w.wall.length; i++) {
      if (i == setup.giraffeIndex) {
        if (people == null || !people.giraffe(w.wall[i].bones)) {
          drawGiraffe(r3, w.wall[i].bones, game.wallKit, hide: game.giraffeHide);
        }
      } else {
        final li = i % game.wallLooks.length;
        if (setup.lizardWall) {
          if (people == null || !people.lizard(i, w.wall[i].bones)) drawHuman(r3, w.wall[i].bones, game.wallLooks[li]);
        } else {
          human('wall$li', w.wall[i].bones, game.wallLooks[li]);
        }
      }
    }
    if (people == null) {
      drawBall(r3, w.ball.pos, w.spinAngle, w.rollAngle,
          fire: fire, design: BallDesign.all[game.ballDesign], radius: setup.ballRadius);
      for (final b in w.balloons) {
        if (b.popped) continue;
        const cols = [Color(0xFFE53935), Color(0xFFFDD835), Color(0xFF1E88E5), Color(0xFF43A047), Color(0xFFEC407A), Color(0xFFFB8C00)];
        final col = cols[b.colorIndex % cols.length];
        r3.sphere(b.at(w.time), b.radius, (n, _) => col, gloss: 0.8, segments: 16);
        final p = b.at(w.time);
        r3.capsule(Vec3(p.x, p.y - b.radius * 1.1, p.z), Vec3(p.x, p.y - b.radius * 1.1 - 0.9, p.z), 0.014, null,
            color: const Color(0xFFF2F2F2), gloss: 0.2);
      }
    }
    canvas.restore();
    _flush3D(canvas, r3);
    if (people != null) {
      people.posts(posts, rubber: rubber);
      people.balloons(w.balloons, w.time);
      people.ball(w.ball.pos, w.spinAngle, w.rollAngle, BallDesign.all[game.ballDesign], game.ballDesign,
          fire: fire, scale: setup.ballScale);
      canvas.save();
      game.applyZoom(canvas);
      people.render(canvas, cam);
      // Geliştirme: ?fizik=1 ile boss'un çarpışma kemikleri modelin üstüne çizilir.
      if (kIsWeb && Uri.base.queryParameters['fizik'] == '1' && (setup.hasGiraffe || setup.bearKeeper || setup.crocKeeper || setup.lizardWall || setup.trollKeeper)) {
        final paint = Paint()
          ..color = const Color(0xAAFF00FF)
          ..strokeCap = StrokeCap.round;
        final shown = setup.lizardWall
            ? [for (final b in w.wall) ...b.bones, if (setup.trollKeeper) ...w.keeper.body.bones]
            : (setup.hasGiraffe ? w.wall[setup.giraffeIndex].bones : w.keeper.body.bones);
        for (final b in shown) {
          if (b.cosmetic) continue;
          final pa = cam.project(b.a), pb = cam.project(b.b);
          final px = cam.project(b.a + Vec3(b.r, 0, 0)).dx - pa.dx;
          canvas.drawLine(pa, pb, paint..strokeWidth = math.max(1.5, px.abs() * 2));
        }
      }
      _drawCrocMarker(canvas);
      canvas.restore();
    }
    canvas.save();
    game.applyZoom(canvas);
    if (fire) _drawFireGlow(canvas, pr, w.ball.pos);
    _drawStroke(canvas);
    canvas.restore();
    _drawVignette(canvas);
  }

  /// Kenar yumuşatma: tarayıcıda (ve istenirse) 3B modeller [ssaa] kat büyük bir
  /// resme çizilip küçültülür; üçgen kenarlarındaki tırtıklar kaybolur.
  /// Telefonda çizim motoru kenarları zaten yumuşattığı için gerekmez.
  // Tarayıcıda her karede 2 kat resim çizmek kareyi 50–60 ms'ye çıkarıyordu (ölçüldü);
  // bu yüzden yalnızca istenirse açık: adres sonuna ?aa=1 (ekran görüntüsü kalitesi için).
  // iOS'ta çizim motoru (Impeller, MSAA) kenarları kendisi yumuşatır.
  static bool supersample = kIsWeb && Uri.base.queryParameters['aa'] == '1';

  void _flush3D(Canvas canvas, Renderer3D r3) {
    if (!supersample) {
      canvas.save();
      game.applyZoom(canvas);
      r3.flush(canvas);
      canvas.restore();
      return;
    }
    // Sabit 2 kat (tam sayı: küçültmede örnekler hizalanır, kıpırtı olmaz; 3 kat tarayıcıda çok pahalı).
    const k = 2.0;
    final w = (game.size.x * k).ceil(), h = (game.size.y * k).ceil();
    final rec = PictureRecorder();
    final c = Canvas(rec)..scale(k);
    game.applyZoom(c);
    r3.flush(c);
    final pic = rec.endRecording();
    final img = pic.toImageSync(w, h);
    pic.dispose();
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        Rect.fromLTWH(0, 0, game.size.x, game.size.y), Paint()..filterQuality = FilterQuality.medium);
    img.dispose();
  }

  /// Ekran kenarlarında hafif mor kararma: gözü ortaya çeker.
  void _drawVignette(Canvas c) {
    final s = game.size;
    final rect = Rect.fromLTWH(0, 0, s.x, s.y);
    c.drawRect(
      rect,
      Paint()
        ..shader = Gradient.radial(
          Offset(s.x / 2, s.y * 0.48),
          s.y * 0.75,
          [const Color(0x00000000), const Color(0x00000000), const Color(0x8A1A0830)],
          const [0, 0.55, 1],
        ),
    );
  }

  /// Direk titremesi: çarpmadan sonra direğin ucu sönümlenerek sallanır (görsel).
  Bone _wobbled(FlightSim w, int i) {
    final p = w.posts[i];
    PostHit? hit;
    for (final h in w.postHits) {
      if (h.post == i) hit = h;
    }
    if (hit == null) return p;
    final t = w.time - hit.time;
    if (t > 1.2) return p;
    final amp = math.min(0.06, hit.speed * 0.004) * math.exp(-5 * t) * math.sin(t * 55);
    if (i == 2) {
      // Üst direk: ortası yukarı-aşağı titrer (uçlar direklere bağlı, az oynar).
      return Bone(p.a + Vec3(0, amp * 0.4, 0), p.b + Vec3(0, amp * 0.4, 0), p.r, p.part);
    }
    // Yan direk: tabanı sabit, tepesi sallanır.
    return Bone(p.a, p.b + Vec3(amp * (i == 0 ? 1 : -1), 0, amp * 0.5), p.r, p.part);
  }

  /// Adrenalin: topun etrafında alev gibi parıltı.
  void _drawFireGlow(Canvas c, Projector pr, Vec3 pos) {
    final r = setup.ballRadius * pr.ppm(pos);
    final pulse = 0.75 + 0.25 * math.sin(game.clock * 12);
    final cpos = pr.project(pos);
    c.drawCircle(cpos, r * 2.4 * pulse, Paint()
      ..color = const Color(0x66FF5A1F)
      ..blendMode = BlendMode.plus
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.9 + 2));
  }

  /// File: gol olunca topun çarptığı yerde dışarı doğru dalgalanır.
  void _drawNet(Canvas c, Projector pr) {
    final d = setup.distance, gx = setup.goalX;
    // Kale kayabilir: ağ yerel x ile çizilir, ekrana kale ortası kadar kaydırılarak.
    Offset px(Vec3 v) => pr.project(Vec3(v.x + gx, v.y, v.z));
    List<Vec3> sh(List<Vec3> l) => [for (final v in l) Vec3(v.x + gx, v.y, v.z)];
    final hw = setup.goalHW;
    const gh = FreeKickSetup.goalHeight;
    const nd = FreeKickSetup.netDepth;
    const backTop = gh * 0.85;

    final sim = game.sim;
    final gt = game.goalTime;
    double bulge(double x, double y) {
      if (sim == null || gt == null) return 0;
      final t = sim.time - gt;
      final env = math.exp(-2.8 * t) * (0.75 + 0.25 * math.cos(16 * t));
      final b = sim.ball.pos;
      final dist2 = (x + gx - b.x) * (x + gx - b.x) + (y - b.y) * (y - b.y);
      return 0.55 * env * math.exp(-dist2 / 0.9);
    }

    Vec3 back(double x, double y) => Vec3(x, y, d + nd + bulge(x, y));

    // Kalenin içinde çim gölgede kalır (derinlik hissi).
    pr.fillPolygon(c, sh([
      Vec3(-hw, 0.005, d), Vec3(hw, 0.005, d), Vec3(hw, 0.005, d + nd), Vec3(-hw, 0.005, d + nd),
    ]), Paint()..color = const Color(0x38100820));

    // Arka yüzün hafif beyaz dolgusu (ağ dokusu hissi).
    pr.fillPolygon(c, sh([
      Vec3(-hw, 0, d + nd), Vec3(hw, 0, d + nd), Vec3(hw, backTop, d + nd), Vec3(-hw, backTop, d + nd),
    ]), Paint()..color = const Color(0x14FFFFFF));

    final net = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 1;
    const cell = 0.25;
    for (var x = -hw; x <= hw + 1e-6; x += cell) {
      for (var y = 0.0; y < backTop - 1e-6; y += cell) {
        final y1 = math.min(y + cell, backTop);
        c.drawLine(px(back(x, y)), px(back(x, y1)), net);
      }
    }
    for (var y = 0.0; y <= backTop + 1e-6; y += cell) {
      for (var x = -hw; x < hw - 1e-6; x += cell) {
        c.drawLine(px(back(x, y)), px(back(x + cell, y)), net);
      }
    }
    // Yan fileler.
    for (final x in [-hw, hw]) {
      for (var t = 0.0; t <= 1.0001; t += 0.125) {
        final z = d + nd * t;
        final top = gh + (backTop - gh) * t;
        c.drawLine(px(Vec3(x, 0, z)), px(Vec3(x, top, z)), net);
      }
      for (var y = 0.0; y <= gh; y += cell) {
        final yb = math.min(y, backTop);
        c.drawLine(px(Vec3(x, y, d)), px(Vec3(x, yb, d + nd)), net);
      }
    }
    // Üst file.
    for (var x = -hw; x <= hw + 1e-6; x += cell * 2) {
      c.drawLine(px(Vec3(x, gh, d)), px(back(x, backTop)), net);
    }
    // Arka destek borusu.
    final bar = Paint()
      ..color = const Color(0xFFB0B8C0)
      ..strokeWidth = math.max(1.5, 0.05 * pr.ppm(Vec3(0, 0, d + nd)))
      ..strokeCap = StrokeCap.round;
    c.drawLine(px(Vec3(-hw, backTop, d + nd)), px(Vec3(hw, backTop, d + nd)), bar);
    for (final x in [-hw, hw]) {
      c.drawLine(px(Vec3(x, 0, d + nd)), px(Vec3(x, backTop, d + nd)), bar);
    }
  }

  /// Timsah boss'u alçakta yattığı ve barajın arkasında kaldığı için zor seçilir: üstünde
  /// nabız gibi atan kırmızı bir ok ve adı durur (3B sahnenin üstüne çizilir).
  void _drawCrocMarker(Canvas c) {
    final k = game.pitch.keeper;
    if (k is! CrocKeeper || game.pitch.outcome != null) return;
    final pulse = 0.6 + 0.4 * math.sin(game.clock * 6);
    final tip = cam.project(Vec3(k.pelvis.x, 1.0, k.pelvis.z));
    final bob = 4 * math.sin(game.clock * 6);
    final y = tip.dy - 6 + bob;
    c.drawPath(
        Path()
          ..moveTo(tip.dx - 11, y - 18)
          ..lineTo(tip.dx + 11, y - 18)
          ..lineTo(tip.dx, y)
          ..close(),
        Paint()..color = Color.fromRGBO(255, 70, 70, 0.55 + 0.4 * pulse));
    TextPaint(
      style: TextStyle(fontFamily: 'Barlow', 
        fontSize: 11,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.5,
        color: Color.fromRGBO(255, 150, 150, 0.8 + 0.2 * pulse),
        shadows: const [Shadow(blurRadius: 4, color: Color(0xCC000000), offset: Offset(0, 1))],
      ),
    ).render(c, 'CROCODILE', Vector2(tip.dx, y - 28), anchor: Anchor.center);
  }

  /// Topun arkasında parlayan, gittikçe incelen iz.
  void _drawTrail(Canvas c, Projector pr) {
    final sim = game.sim;
    if (sim == null || sim.trail.length < 2) return;
    final n = sim.trail.length;
    final start = math.max(0, n - 90);
    final glow = Paint()
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final core = Paint()..strokeCap = StrokeCap.round;
    for (var i = start + 2; i < n; i += 2) {
      final t = (i - start) / (n - start); // 0 eski → 1 yeni
      final a = sim.trail[i - 2], b = sim.trail[i];
      final w = BallPhysics.radius * 2 * pr.ppm(b) * (0.25 + 0.6 * t);
      final pa = pr.project(a), pb = pr.project(b);
      c.drawLine(pa, pb, glow
        ..color = game.powerShot
            ? Color.fromRGBO(255, 80, 20, 0.6 * t)
            : Color.fromRGBO(255, 200, 60, 0.35 * t)
        ..strokeWidth = w * (game.powerShot ? 2.6 : 1.6));
      c.drawLine(pa, pb, core
        ..color = game.powerShot
            ? Color.fromRGBO(255, 230, 120, 0.9 * t)
            : Color.fromRGBO(255, 255, 230, 0.7 * t)
        ..strokeWidth = w * 0.45);
    }
  }

  /// Parmakla çizilen, ışıldayan eğri. Ucunda hedef halkası.
  void _drawStroke(Canvas c) {
    if (game.stroke.length < 2) return;
    final faded = game.phase != Phase.aiming;
    final path = Sketch.smoothPath(game.stroke);
    final alpha = faded ? 0.3 : 1.0;
    // Koyu alt çizgi: açık çimde de çizgi kaybolmasın.
    c.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 9
      ..color = Color.fromRGBO(10, 20, 50, 0.35 * alpha));
    c.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 12
      ..color = Color.fromRGBO(80, 220, 255, 0.45 * alpha)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 5
      ..color = Color.fromRGBO(255, 255, 255, 0.95 * alpha));
    if (!faded) {
      final end = game.stroke.last;
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFF50DCFF);
      c.drawCircle(end, 11, ring);
      c.drawCircle(end, 3, Paint()..color = const Color(0xFFFFFFFF));
    }
  }
}

/// Gol kutlaması (konfeti + ışık patlaması) ve direk kıvılcımları.
class Celebration extends Component with HasGameReference<InkickGame> {
  final _rng = math.Random();
  final List<_Bit> _bits = [];
  double _flash = 0;

  static const _colors = [
    Color(0xFFFFD23F), Color(0xFFFF4D6D), Color(0xFF50DCFF),
    Color(0xFF7CFC6B), Color(0xFFFFFFFF), Color(0xFFB57CFF),
  ];

  void goal({bool big = false}) {
    _flash = big ? 0.55 : 0.35;
    final w = game.size.x;
    final count = big ? 180 : 110;
    for (var i = 0; i < count; i++) {
      final fromLeft = i.isEven;
      _bits.add(_Bit(
        pos: Offset(fromLeft ? -10 : w + 10, game.size.y * (0.15 + _rng.nextDouble() * 0.3)),
        vel: Offset((fromLeft ? 1 : -1) * (120 + _rng.nextDouble() * 260),
            -260 - _rng.nextDouble() * 320),
        color: _colors[_rng.nextInt(_colors.length)],
        size: 5 + _rng.nextDouble() * 6,
        spin: (_rng.nextDouble() - 0.5) * 14,
        life: 2.6,
        gravity: 420,
        drag: 0.9,
      ));
    }
  }

  void sparks(Offset at) {
    for (var i = 0; i < 26; i++) {
      final a = _rng.nextDouble() * 2 * math.pi;
      final s = 80 + _rng.nextDouble() * 220;
      _bits.add(_Bit(
        pos: at,
        vel: Offset(math.cos(a), math.sin(a)) * s,
        color: const Color(0xFFFFE08A),
        size: 2.5,
        spin: 0,
        life: 0.5,
        gravity: 300,
        drag: 0.5,
      ));
    }
  }

  @override
  void update(double dt) {
    _flash = math.max(0, _flash - dt * 1.4);
    for (final b in _bits) {
      b.vel = Offset(b.vel.dx * math.pow(b.drag, dt * 3), b.vel.dy + b.gravity * dt);
      b.pos += b.vel * dt;
      b.angle += b.spin * dt;
      b.age += dt;
    }
    _bits.removeWhere((b) => b.age > b.life);
  }

  @override
  void render(Canvas canvas) {
    if (_flash > 0) {
      canvas.drawRect(Rect.fromLTWH(0, 0, game.size.x, game.size.y),
          Paint()..color = Color.fromRGBO(255, 245, 200, _flash * 0.5));
    }
    final p = Paint();
    for (final b in _bits) {
      final fade = (1 - b.age / b.life).clamp(0.0, 1.0);
      p.color = b.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(b.pos.dx, b.pos.dy);
      canvas.rotate(b.angle);
      // Dönen konfeti: genişliği salınır, düz bir kâğıt parçası gibi.
      final wobble = math.cos(b.angle * 2).abs() * 0.8 + 0.2;
      canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: b.size * wobble, height: b.size * 0.6), p);
      canvas.restore();
    }
  }
}

class _Bit {
  Offset pos, vel;
  final Color color;
  final double size, spin, life, gravity, drag;
  double angle = 0, age = 0;
  _Bit({
    required this.pos,
    required this.vel,
    required this.color,
    required this.size,
    required this.spin,
    required this.life,
    required this.gravity,
    required this.drag,
  });
}

/// Skor tabelası, ipucu ve sonuç yazısı. (Geçici: metinler ileride dil dosyasına taşınacak.)
class Hud extends Component with HasGameReference<InkickGame> {
  static const _shadow = [Shadow(blurRadius: 8, color: Color(0xAA000000), offset: Offset(0, 3))];

  final _score = TextPaint(
    style: const TextStyle(fontFamily: 'Barlow', fontSize: 21, fontWeight: FontWeight.w800, color: Color(0xFFFFFFFF)),
  );
  final _small = TextPaint(
    style: const TextStyle(fontFamily: 'Barlow', fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFFB9C2D8)),
  );
  final _tiny = TextPaint(
    style: const TextStyle(fontFamily: 'Barlow', 
        fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFE8ECF5), letterSpacing: 1.1),
  );
  final _tag = TextPaint(
    style: const TextStyle(fontFamily: 'Barlow', 
        fontSize: 12,
        fontWeight: FontWeight.w900,
        color: Color(0xFFFFD23F),
        letterSpacing: 1,
        shadows: [Shadow(blurRadius: 4, color: Color(0xCC000000), offset: Offset(0, 1))]),
  );
  final _bossTag = TextPaint(
    style: const TextStyle(fontFamily: 'Barlow', 
        fontSize: 12,
        fontWeight: FontWeight.w900,
        color: Color(0xFFFF6B6B),
        letterSpacing: 1.5,
        shadows: [Shadow(blurRadius: 4, color: Color(0xCC000000), offset: Offset(0, 1))]),
  );
  final _hint = TextPaint(
    style: const TextStyle(fontFamily: 'Barlow', fontSize: 19, fontWeight: FontWeight.w700, color: Color(0xFFFFFFFF)),
  );

  /// Sonuç yazısı: kalın, eğik, koyu mürekkep kenarlı (oyunun çizgi roman stiliyle aynı).
  TextPaint _big(Color color) => TextPaint(
        style: TextStyle(fontFamily: 'Barlow', 
          fontSize: 68,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          color: color,
          letterSpacing: 1,
          shadows: _shadow,
        ),
      );
  TextPaint _bigInk() => TextPaint(
        style: TextStyle(fontFamily: 'Barlow', 
          fontSize: 68,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          letterSpacing: 1,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..strokeJoin = StrokeJoin.round
            ..color = const Color(0xFF160B1C),
        ),
      );

  /// İlk açılış rehberi: topun üstünde nabız gibi atan halka, kaleye doğru çizilen ışıklı eğri ve onu
  /// izleyen parmak. Oyuncu ilk atışını yapana dek döner.
  void _drawTutorial(Canvas canvas, Vector2 s) {
    final k = game.size.x / s.x; // HUD ölçeği
    final since = game.clock - game.tutorialDoneAt;
    if (since < 2.8) {
      // Atış yapıldı: kısa tebrik.
      final a = since < 0.2 ? since / 0.2 : (since > 2.4 ? (2.8 - since) / 0.4 : 1.0);
      _plate(canvas, s, s.y * 0.30, 'NICE!', 'The ball goes where you draw. Bend the line to add curve.', a);
      return;
    }
    if (!game.tutorialActive || game.menuOpen || game.phase != Phase.aiming || game.stroke.isNotEmpty) return;
    final ball = game.ballScreen / k;
    final goal = game.camera3d.project(Vec3(game.setup.goalX, 1.3, game.setup.distance)) / k;
    final t = game.clock;

    // Işıklı eğri: toptan kaleye, hafif bükülmüş.
    final end = goal + Offset(s.x * 0.06, s.y * 0.06);
    final path = Path()
      ..moveTo(ball.dx, ball.dy)
      ..cubicTo(ball.dx - s.x * 0.18, ball.dy - (ball.dy - end.dy) * 0.35, end.dx - s.x * 0.2, end.dy + (ball.dy - end.dy) * 0.3, end.dx, end.dy);
    final m = path.computeMetrics().first;
    final cycle = (t * 0.5) % 1.7; // 0..1,7: çiz, bekle
    final x = (cycle / 1.2).clamp(0.0, 1.0);
    final p = x * x * (3 - 2 * x);
    final part = m.extractPath(0, m.length * p);
    canvas.drawPath(part, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x6650DCFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawPath(part, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFFFFF));

    // Topun çevresinde nabız halkası
    final pulse = 0.5 + 0.5 * math.sin(t * 5);
    canvas.drawCircle(ball, 24 + 6 * pulse, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..color = Color.fromRGBO(255, 210, 63, 0.55 + 0.4 * pulse));

    // Parmak: eğri boyunca ilerler (daire + dalga).
    final fingerAt = m.getTangentForOffset(m.length * p)!.position;
    canvas.drawCircle(fingerAt, 20, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = const Color(0x88FFFFFF));
    canvas.drawCircle(fingerAt, 13, Paint()..color = const Color(0xE6FFFFFF));
    canvas.drawCircle(fingerAt, 13, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = const Color(0xFF160B1C));

    _plate(canvas, s, s.y * 0.42, 'DRAW AND RELEASE', 'Press the ball, draw toward the goal, then lift your finger.', 1);
  }

  /// Eğik, koyu plaka üzerinde başlık ve açıklama (rehber ve tebrik).
  void _plate(Canvas canvas, Vector2 s, double cy, String title, String sub, double a) {
    final w = math.min(s.x - 36, 340.0), h = 84.0;
    final r = Rect.fromCenter(center: Offset(s.x / 2, cy), width: w, height: h);
    final path = Path()
      ..moveTo(r.left + 14, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right - 14, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..close();
    canvas.drawPath(path, Paint()..color = Color.fromRGBO(11, 6, 24, 0.82 * a));
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..color = Color.fromRGBO(255, 210, 63, a));
    TextPaint(
      style: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 34,
        fontWeight: FontWeight.w800,
        fontStyle: FontStyle.italic,
        letterSpacing: 1,
        color: Color.fromRGBO(255, 210, 63, a),
      ),
    ).render(canvas, title, Vector2(s.x / 2, r.top + 28), anchor: Anchor.center);
    TextPaint(
      style: TextStyle(fontFamily: 'Barlow', fontSize: 15.5, fontWeight: FontWeight.w700, color: Color.fromRGBO(255, 255, 255, a)),
    ).render(canvas, sub, Vector2(s.x / 2, r.top + 60), anchor: Anchor.center);
  }

  void _pill(Canvas c, Rect r) {
    // Eğik plaka: menüdeki yayın grafiği diliyle aynı.
    final k = math.min(8.0, r.height * 0.3);
    final path = Path()
      ..moveTo(r.left + k, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right - k, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..close();
    c.drawPath(path, Paint()..color = const Color(0xB30B1A33));
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0x66FFFFFF));
  }

  @override
  void render(Canvas canvas) {
    // Menü açıkken oyun arayüzü (puan, kat, ipucu) menü başlıklarının üstüne binmesin.
    if (game.menuOpen) return;
    // Tasarım 390 px genişlik içindir; dar/geniş ekrana oranlanır (yazılar taşmasın).
    final k = uiScale(game.size.x);
    canvas.save();
    canvas.scale(k);
    _renderUi(canvas, game.size / k);
    canvas.restore();
  }

  void _renderUi(Canvas canvas, Vector2 s) {

    // Sağ üst: puan ve gol / atış.
    final scoreText = '${game.score}';
    final sub = 'GOALS ${game.goals}/${game.shots}';
    final sw = _score.getLineMetrics(scoreText).width + _small.getLineMetrics(sub).width + 14;
    final scoreRect = Rect.fromLTWH(s.x - sw - 40, 14, sw + 28, 36);
    _pill(canvas, scoreRect);
    _score.render(canvas, scoreText, Vector2(scoreRect.left + 14, scoreRect.center.dy),
        anchor: Anchor.centerLeft);
    _small.render(canvas, sub, Vector2(scoreRect.right - 14, scoreRect.center.dy),
        anchor: Anchor.centerRight);

    // Sağ üst, puanın altında: kat ve deneme hakları (Trol Kulesi), altında bu katın şakaları.
    {
      final floorText = 'LEVEL ${game.floor}';
      final fw = _score.getLineMetrics(floorText).width;
      final r = Rect.fromLTWH(s.x - fw - 86, 58, fw + 74, 30);
      _pill(canvas, r);
      _score.render(canvas, floorText, Vector2(r.left + 12, r.center.dy), anchor: Anchor.centerLeft);
      for (var i = 0; i < 3; i++) {
        final on = i < game.attemptsLeft;
        canvas.drawCircle(Offset(r.right - 46 + i * 15, r.center.dy), 5,
            Paint()..color = on ? const Color(0xFFFFD23F) : const Color(0x55FFFFFF));
      }
      var y = r.bottom + 14;
      if (game.dailyMode) {
        _tag.render(canvas, 'DAILY CHAOS', Vector2(r.right - 8, y), anchor: Anchor.centerRight);
        y += 17;
      }
      if (game.bossKick) {
        final names = InkickGame.bossNames.values.toList();
        _bossTag.render(canvas, 'BOSS · ${names[((game.floor - 1) ~/ 5) % names.length]}', Vector2(r.right - 8, y),
            anchor: Anchor.centerRight);
        y += 17;
      }
      for (final p in game.setup.pranks) {
        final label = p == Prank.twoBalls ? 'TWO BALLS · ${game.levelGoals}/2' : p.title;
        _tag.render(canvas, label, Vector2(r.right - 8, y), anchor: Anchor.centerRight);
        y += 17;
      }
    }

    // Sol üst: tribün coşkusu çubuğu ve seri.
    final barRect = Rect.fromLTWH(14, 14, math.min(150, s.x * 0.38), 36);
    _pill(canvas, barRect);
    final trackL = barRect.left + 14, trackR = barRect.right - 14;
    _tiny.render(canvas, game.streak >= 2 ? 'HYPE  ·  STREAK ${game.streak}' : 'HYPE',
        Vector2(trackL, barRect.top + 11), anchor: Anchor.centerLeft);
    final track = RRect.fromLTRBR(trackL, barRect.top + 20, trackR, barRect.top + 27, const Radius.circular(4));
    canvas.drawRRect(track, Paint()..color = const Color(0x44FFFFFF));
    if (game.hype > 0.01) {
      canvas.drawRRect(
        RRect.fromLTRBR(trackL, barRect.top + 20, trackL + (trackR - trackL) * game.hype,
            barRect.top + 27, const Radius.circular(4)),
        Paint()
          ..shader = Gradient.linear(Offset(trackL, 0), Offset(trackR, 0),
              [const Color(0xFFFFE14D), const Color(0xFFFF8A3D), const Color(0xFFFF3D6E)], const [0, 0.5, 1]),
      );
    }

    // Sol üst, ikinci satır: adrenalin çubuğu.
    final adr = Rect.fromLTWH(14, 56, barRect.width, 26);
    _pill(canvas, adr);
    final aL = adr.left + 12, aR = adr.right - 12;
    final ready = game.adrenalineReady;
    final pulse = ready ? 0.6 + 0.4 * math.sin(game.clock * 10) : 1.0;
    canvas.drawRRect(RRect.fromLTRBR(aL, adr.center.dy - 4, aR, adr.center.dy + 4, const Radius.circular(4)),
        Paint()..color = const Color(0x44FFFFFF));
    if (game.adrenaline > 0.01) {
      canvas.drawRRect(
        RRect.fromLTRBR(aL, adr.center.dy - 4, aL + (aR - aL) * game.adrenaline, adr.center.dy + 4,
            const Radius.circular(4)),
        Paint()
          ..shader = Gradient.linear(Offset(aL, 0), Offset(aR, 0),
              [const Color(0xFFFF3D3D), Color.fromRGBO(255, 230, 80, pulse)]),
      );
    }
    _tiny.render(canvas, 'ADRENALINE', Vector2(aL + 2, adr.center.dy), anchor: Anchor.centerLeft);

    if (game.phase == Phase.aiming && game.stroke.isEmpty) {
      final hint = ready ? 'ADRENALINE FULL! Draw for a rocket shot' : 'Draw a curve from the ball to the goal';
      final hw = _hint.getLineMetrics(hint).width;
      final r = Rect.fromCenter(center: Offset(s.x / 2, s.y * 0.93), width: hw + 32, height: 38);
      _pill(canvas, r);
      if (ready) {
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Color.fromRGBO(255, 120, 40, pulse));
      }
      _hint.render(canvas, hint, Vector2(r.center.dx, r.center.dy), anchor: Anchor.center);
    }

    _drawTutorial(canvas, s);

    // Yeni top açıldı bildirimi.
    final ts = game.clock - game.toastAt;
    if (game.toast != null && ts < 2.6) {
      final a = ts < 0.25 ? ts / 0.25 : (ts > 2.2 ? (2.6 - ts) / 0.4 : 1.0);
      final tp = TextPaint(
        style: TextStyle(fontFamily: 'Barlow', 
            fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.5,
            color: Color.fromRGBO(255, 210, 63, a)),
      );
      final tw = tp.getLineMetrics(game.toast!).width;
      final r = Rect.fromCenter(center: Offset(s.x / 2, 108), width: tw + 36, height: 34);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(17)),
          Paint()..color = Color.fromRGBO(40, 10, 70, 0.85 * a));
      tp.render(canvas, game.toast!, Vector2(r.center.dx, r.center.dy), anchor: Anchor.center);
    }

    // Boss girişi: "BOSS · ZÜRAFA BARAJDA!" (ilk karşılaşmada altında ipucu, daha uzun kalır).
    final since = game.clock - game.bossIntroAt;
    final introLen = game.showBossHint ? 4.4 : 2.4;
    if (game.bossKick && game.phase == Phase.aiming && since < introLen) {
      final a = since < 0.2 ? since / 0.2 : (since > introLen - 0.4 ? (introLen - since) / 0.4 : 1.0);
      final y = s.y * 0.5;
      canvas.drawRect(Rect.fromLTWH(0, y - 44, s.x, 88),
          Paint()..color = Color.fromRGBO(120, 0, 40, 0.75 * a));
      final boss = TextPaint(
        style: TextStyle(fontFamily: 'Barlow', 
            fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 6,
            color: Color.fromRGBO(255, 210, 63, a)),
      );
      final name = TextPaint(
        style: TextStyle(fontFamily: 'Barlow', 
            fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 1,
            color: Color.fromRGBO(255, 255, 255, a), shadows: _shadow),
      );
      boss.render(canvas, 'BOSS', Vector2(s.x / 2, y - 18), anchor: Anchor.center);
      final title = game.setup.trollKeeper
          ? 'FINAL TEST: THE TROLL IS IN GOAL!'
          : game.setup.lizardWall
          ? 'LIZARD MEN IN THE WALL!'
          : game.setup.crocKeeper
          ? 'THE CROCODILE IS IN GOAL!'
          : (game.setup.bearKeeper ? 'THE BEAR IS IN GOAL!' : 'THE GIRAFFE IS IN THE WALL!');
      final tw = name.getLineMetrics(title).width;
      canvas.save();
      canvas.translate(s.x / 2, y + 14);
      final fit = math.min(1.0, (s.x - 32) / tw);
      canvas.scale(fit);
      name.render(canvas, title, Vector2.zero(), anchor: Anchor.center);
      canvas.restore();
      if (game.showBossHint) {
        // İpucu kartı: boss'un zayıf yanı (tasarım 4.6).
        final hint = game.setup.trollKeeper
            ? 'TIP: It cannot bend down. Aim for the low corners!'
            : game.setup.lizardWall
            ? 'TIP: They jump very high. Shoot hard along the ground!'
            : game.setup.crocKeeper
            ? 'TIP: It stops low shots. Go for the top corners!'
            : game.setup.bearKeeper
            ? 'TIP: Slow to react. Add lots of curve!'
            : 'TIP: The gap between the legs and both sides are open!';
        final hp = TextPaint(
          style: TextStyle(fontFamily: 'Barlow', fontSize: 15, fontWeight: FontWeight.w800, color: Color.fromRGBO(255, 230, 140, a)),
        );
        final hw = hp.getLineMetrics(hint).width;
        final card = Rect.fromCenter(center: Offset(s.x / 2, y + 66), width: hw + 28, height: 34);
        canvas.drawRRect(RRect.fromRectAndRadius(card, const Radius.circular(17)),
            Paint()..color = Color.fromRGBO(20, 10, 40, 0.85 * a));
        hp.render(canvas, hint, Vector2(card.center.dx, card.center.dy), anchor: Anchor.center);
      }
    }

    // Yeni katın şaka kartı: "TROL ŞAKASI" ve her şakanın adı ile kısa açıklaması.
    final pSince = game.clock - game.floorIntroAt;
    if (!game.bossKick && game.setup.pranks.isNotEmpty && game.phase == Phase.aiming && pSince < 3.6) {
      final a = pSince < 0.2 ? pSince / 0.2 : (pSince > 3.2 ? (3.6 - pSince) / 0.4 : 1.0);
      final pr = game.setup.pranks.toList();
      final y = s.y * 0.5;
      final hgt = 68.0 + pr.length * 58;
      final panel = Rect.fromLTWH(0, y - hgt / 2, s.x, hgt);
      canvas.drawRect(panel, Paint()..color = Color.fromRGBO(16, 10, 32, 0.9 * a));
      for (final yy in [panel.top, panel.bottom - 3]) {
        canvas.drawRect(Rect.fromLTWH(0, yy, s.x, 3), Paint()..color = Color.fromRGBO(255, 210, 63, a));
      }
      TextPaint(
        style: TextStyle(fontFamily: 'Barlow', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 4, color: Color.fromRGBO(255, 210, 63, a)),
      ).render(canvas, 'CHAOS TWIST · LEVEL ${game.floor}', Vector2(s.x / 2, y - hgt / 2 + 24), anchor: Anchor.center);
      for (var i = 0; i < pr.length; i++) {
        final cy = y - hgt / 2 + 70 + i * 58;
        TextPaint(
          style: TextStyle(fontFamily: 'Barlow', fontSize: 30, fontWeight: FontWeight.w800, fontStyle: FontStyle.italic, color: Color.fromRGBO(255, 255, 255, a), shadows: _shadow),
        ).render(canvas, pr[i].title, Vector2(s.x / 2, cy), anchor: Anchor.center);
        TextPaint(
          style: TextStyle(fontFamily: 'Barlow', fontSize: 16, fontWeight: FontWeight.w500, letterSpacing: 0.5, color: Color.fromRGBO(220, 226, 245, a)),
        ).render(canvas, pr[i].hint, Vector2(s.x / 2, cy + 25), anchor: Anchor.center);
      }
    }

    // Kule bitti: ulaşılan kat ve rekor.
    final oSince = game.clock - game.towerOverAt;
    if (oSince < 3.2) {
      final a = oSince < 0.2 ? oSince / 0.2 : (oSince > 2.8 ? (3.2 - oSince) / 0.4 : 1.0);
      final win = game.overTitle.contains('COMPLETE');
      final y = s.y * 0.42;
      canvas.drawRect(Rect.fromLTWH(0, y - 56, s.x, 112), Paint()..color = Color.fromRGBO(20, 8, 30, 0.86 * a));
      TextPaint(
        style: TextStyle(fontFamily: 'Barlow', fontSize: 34, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic,
            color: win ? Color.fromRGBO(255, 210, 63, a) : Color.fromRGBO(255, 80, 80, a), shadows: _shadow),
      ).render(canvas, game.overTitle, Vector2(s.x / 2, y - 14), anchor: Anchor.center);
      TextPaint(
        style: TextStyle(fontFamily: 'Barlow', fontSize: 16, fontWeight: FontWeight.w800, color: Color.fromRGBO(255, 255, 255, a)),
      ).render(canvas, game.overSub,
          Vector2(s.x / 2, y + 26), anchor: Anchor.center);
    }

    // Saatli atış: kalan süre büyük sayıyla; son 3 saniyede kırmızı ve titrek.
    if (game.setup.pranks.contains(Prank.timedShot) && game.phase == Phase.aiming && game.aimTimer >= 0) {
      final left = (InkickGame.timedShotSeconds - game.aimTimer).clamp(0.0, 99.0);
      final urgent = left <= 3;
      final pulse = urgent ? 1 + 0.12 * math.sin(game.clock * 14) : 1.0;
      TextPaint(
        style: TextStyle(fontFamily: 'Barlow', 
            fontSize: 56 * pulse,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            color: urgent ? const Color(0xFFFF4D4D) : const Color(0xFFFFFFFF),
            shadows: _shadow),
      ).render(canvas, left.ceil().toString(), Vector2(s.x / 2, s.y * 0.52), anchor: Anchor.center);
    }
    final tuSince = game.clock - game.timeUpAt;
    if (tuSince < 1.4) {
      final a = tuSince < 0.15 ? tuSince / 0.15 : (tuSince > 1.0 ? (1.4 - tuSince) / 0.4 : 1.0);
      TextPaint(
        style: TextStyle(fontFamily: 'Barlow', 
            fontSize: 38,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            color: Color.fromRGBO(255, 77, 77, a),
            shadows: _shadow),
      ).render(canvas, "TIME'S UP!", Vector2(s.x / 2, s.y * 0.52), anchor: Anchor.center);
    }

    final sim = game.sim;
    if (game.phase == Phase.result && sim != null) {
      final (text, color) = switch (sim.outcome!) {
        Outcome.goal => sim.topCorner
            ? ('TOP CORNER!', const Color(0xFFFF4DD2))
            : (sim.offThePost ? ('OFF THE POST!', const Color(0xFFFFD23F)) : ('GOAL!', const Color(0xFFFFD23F))),
        Outcome.saved => sim.caught
            ? ('CAUGHT!', const Color(0xFFFFFFFF))
            : ('SAVED!', const Color(0xFFFFFFFF)),
        Outcome.wall => ('WALL', const Color(0xFFFFFFFF)),
        Outcome.post => (sim.postHits.isNotEmpty && sim.postHits.last.crossbar ? 'CROSSBAR!' : 'POST!',
            const Color(0xFFFFE08A)),
        Outcome.miss => ('WIDE', const Color(0xFFFFFFFF)),
      };
      // Yazı büyüyerek gelir.
      final t = game.resultTime;
      final scale = t < 0.25 ? 0.4 + 0.8 * (t / 0.25) : 1.2 - 0.2 * math.min(1, (t - 0.25) / 0.2);
      canvas.save();
      // Aksiyonu (kale, baraj) kapatmasın: çimin üstünde, coşku bandının hemen üstünde.
      canvas.translate(s.x / 2, s.y * 0.6);
      final big = _big(color);
      // Dar ekranda uzun yazı ("DİREKTEN GOL!") taşmasın.
      final width = big.getLineMetrics(text).width;
      final fit = math.min(1.0, (s.x - 40) / (width * 1.2));
      canvas.scale(scale * fit);
      _bigInk().render(canvas, text, Vector2.zero(), anchor: Anchor.center);
      big.render(canvas, text, Vector2.zero(), anchor: Anchor.center);
      canvas.restore();
    }
  }
}
