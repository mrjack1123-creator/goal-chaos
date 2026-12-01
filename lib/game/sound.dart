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

  static const _files = [
    'kick.wav', 'post.wav', 'net.wav', 'glove.wav', 'whistle.wav',
    'crowd.wav', 'cheer.wav', 'ooh.wav', 'pling.wav',
    // Boss'lar: giriş ve gol yiyince.
    'roar.wav', 'growl.wav', 'hiss.wav', 'chatter.wav', 'snort.wav', 'groan.wav', 'snap.wav', 'stomp.wav',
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
    if (!enabled || _started || muted) return;
    _started = true;
    try {
      _crowd = await FlameAudio.loop('crowd.wav', volume: 0.25);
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
  }
}
