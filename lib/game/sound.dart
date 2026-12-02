import 'dart:async';

import 'package:flame_audio/flame_audio.dart';

/// Oyunun sesleri. Hepsi `tools/synth/synth.dart` ile kodla üretilir.
///
/// Tarayıcılar sesi ilk dokunuştan önce başlatmaya izin vermez; bu yüzden
/// kalabalık uğultusu ilk dokunuşta [unlock] ile başlar.
class Sound {
  Sound._();

  /// Testlerde ve sessiz modda kapalı.
  static bool enabled = true;
  static bool muted = false;

  static AudioPlayer? _crowd;
  static bool _loaded = false;
  static bool _started = false;
  static bool _starting = false;

  // Müzik: menüde ve oyunda ayrı döngü (tools/synth/muzik.dart). İstenen parça [setMusic] ile
  // bildirilir; tarayıcı izin verince (ilk dokunuş) çalmaya başlar.
  static AudioPlayer? _music;
  static String? _musicPlaying;
  static String _musicWant = 'muzik_menu';
  static double _musicVol = 0.38;

  static const _files = [
    'kick.wav', 'post.wav', 'net.wav', 'glove.wav', 'whistle.wav',
    'crowd.wav', 'cheer.wav', 'ooh.wav', 'pling.wav',
    // Boss'lar: giriş ve gol yiyince.
    'roar.wav', 'growl.wav', 'hiss.wav', 'chatter.wav', 'snort.wav', 'groan.wav', 'snap.wav', 'stomp.wav',
    'muzik_menu.wav', 'muzik_oyun.wav',
  ];

  static Future<void> load() async {
    if (!enabled || _loaded) return;
    try {
      await FlameAudio.audioCache.loadAll(_files);
      _loaded = true;
    } catch (_) {
      enabled = false; // ses desteklenmiyorsa oyun sessiz devam eder
    }
  }

  /// İlk dokunuşta kalabalık uğultusunu başlatır.
  static Future<void> unlock() async {
    if (!enabled || _started || _starting || muted) return;
    _starting = true;
    try {
      _crowd = await FlameAudio.loop('crowd.wav', volume: 0.25);
      _started = true;
    } catch (_) {}
    _starting = false;
    await _applyMusic();
  }

  /// Çalmasını istediğin müzik parçası ([name]: 'muzik_menu' ya da 'muzik_oyun') ve sesi.
  static Future<void> setMusic(String name, double volume) async {
    _musicWant = name;
    _musicVol = volume;
    await _applyMusic();
  }

  static Future<void> _applyMusic() async {
    if (!enabled || !_started) return;
    try {
      if (muted) {
        await _music?.setVolume(0);
        return;
      }
      if (_musicPlaying == _musicWant && _music != null) {
        await _music!.setVolume(_musicVol);
        return;
      }
      await _music?.stop();
      _music = null;
      _musicPlaying = _musicWant;
      _music = await FlameAudio.loop(_musicWant + '.wav', volume: _musicVol);
    } catch (_) {}
  }

  static void play(String name, {double volume = 1}) {
    if (!enabled || muted) return;
    unawaited(() async {
      try {
        await FlameAudio.play('$name.wav', volume: volume.clamp(0.0, 1.0));
      } catch (_) {}
    }());
  }

  /// Tribün coşkusuna göre uğultunun sesi (0..1).
  static double _lastCrowd = -1;
  static void crowd(double energy) {
    final v = muted ? 0.0 : 0.18 + 0.5 * energy;
    if ((v - _lastCrowd).abs() < 0.03) return;
    _lastCrowd = v;
    try {
      _crowd?.setVolume(v.clamp(0.0, 1.0));
    } catch (_) {}
  }

  static void setMuted(bool m) {
    muted = m;
    _lastCrowd = -1;
    crowd(0);
    if (!m) unlock();
    _applyMusic();
  }
}
