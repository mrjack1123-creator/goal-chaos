// Inkick müzik döngülerini kodla üretir (lisans sorunu olmasın diye).
// Çalıştırma: dart tools/synth/muzik.dart
// Çıktı: assets/audio/muzik_menu.wav ve muzik_oyun.wav (16 bit, mono, 22050 Hz, kesintisiz döngü)
//
// Tür: enerjili spor yayını müziği. La minör, Am – F – C – G dizisi (her akor 2 ölçü, toplam 8 ölçü).
// Katmanlar: pedal (pad), bas, vurmalılar (kick, klap, hi-hat), arpej sentezleyici.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const rate = 22050;
final rng = math.Random(7);

double hz(int midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

Float64List lowpass(Float64List x, double cutoff) {
  final a = math.exp(-2 * math.pi * cutoff / rate);
  final y = Float64List(x.length);
  var s = 0.0;
  for (var i = 0; i < x.length; i++) {
    s = (1 - a) * x[i] + a * s;
    y[i] = s;
  }
  return y;
}

Float64List highpass(Float64List x, double cutoff) {
  final lp = lowpass(x, cutoff);
  return Float64List.fromList([for (var i = 0; i < x.length; i++) x[i] - lp[i]]);
}

double saw(double phase) => 2 * (phase - phase.floorToDouble()) - 1;

/// [song] içine [part]'ı [start] sn'den itibaren toplar (taşan kısım sonda kesilir).
void mixIn(Float64List song, Float64List part, double start, [double gain = 1]) {
  final o = (start * rate).round();
  for (var i = 0; i < part.length; i++) {
    final j = o + i;
    if (j >= 0 && j < song.length) song[j] += part[i] * gain;
  }
}

Float64List kick() {
  final n = (0.32 * rate).round();
  final y = Float64List(n);
  var phase = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / rate;
    final f = 45 + 110 * math.exp(-t * 28);
    phase += f / rate;
    y[i] = math.sin(2 * math.pi * phase) * math.exp(-t * 11) * (1 - math.exp(-t * 900));
  }
  return y;
}

Float64List clap() {
  final n = (0.22 * rate).round();
  final raw = Float64List(n);
  for (var i = 0; i < n; i++) {
    final t = i / rate;
    // Üç çok kısa patlama + uzun kuyruk: klap hissi.
    final env = math.exp(-t * 22) + 0.8 * math.exp(-((t - 0.011).abs()) * 400) + 0.7 * math.exp(-((t - 0.022).abs()) * 400);
    raw[i] = (rng.nextDouble() * 2 - 1) * env;
  }
  return highpass(lowpass(raw, 5200), 900);
}

Float64List hat({bool open = false}) {
  final n = ((open ? 0.2 : 0.05) * rate).round();
  final raw = Float64List(n);
  for (var i = 0; i < n; i++) {
    raw[i] = (rng.nextDouble() * 2 - 1) * math.exp(-i / rate * (open ? 18 : 90));
  }
  return highpass(raw, 6500);
}

/// Bas: testere, alçak geçiren, kısa zarf.
Float64List bass(int midi, double len) {
  final n = (len * rate).round();
  final y = Float64List(n);
  final f = hz(midi);
  for (var i = 0; i < n; i++) {
    final t = i / rate;
    final env = math.min(1.0, t * 120) * math.exp(-t * 3.2);
    y[i] = (saw(f * t) * 0.7 + math.sin(2 * math.pi * f * t) * 0.6) * env;
  }
  return lowpass(y, 520);
}

/// Pedal: üç hafif ayarsız testere; ağır giriş ve çıkış.
Float64List pad(List<int> midis, double len) {
  final n = (len * rate).round();
  final y = Float64List(n);
  for (final m in midis) {
    for (final det in [-0.004, 0.0, 0.004]) {
      final f = hz(m) * (1 + det);
      for (var i = 0; i < n; i++) {
        final t = i / rate;
        final env = math.min(1.0, t / 0.35) * math.min(1.0, (len - t) / 0.4);
        y[i] += saw(f * t) * env * 0.12;
      }
    }
  }
  return lowpass(y, 1500);
}

/// Arpej notası: kısa, parlak, hızlı sönen.
Float64List pluck(int midi, [double len = 0.22]) {
  final n = (len * rate).round();
  final y = Float64List(n);
  final f = hz(midi);
  for (var i = 0; i < n; i++) {
    final t = i / rate;
    final env = math.min(1.0, t * 400) * math.exp(-t * 14);
    final sq = math.sin(2 * math.pi * f * t) >= 0 ? 1.0 : -1.0;
    y[i] = (sq * 0.35 + saw(f * 2.003 * t) * 0.25) * env;
  }
  return lowpass(y, 4200);
}

/// Hafif yankı (gecikme).
Float64List echo(Float64List x, double delay, double feedback, int taps) {
  final d = (delay * rate).round();
  final y = Float64List.fromList(x);
  for (var k = 1; k <= taps; k++) {
    final g = math.pow(feedback, k).toDouble();
    for (var i = 0; i + d * k < y.length; i++) {
      y[i + d * k] += x[i] * g;
    }
  }
  return y;
}

// Akorlar (her biri 2 ölçü): Am, F, C, G
const chords = [
  [57, 60, 64], // A3 C4 E4
  [53, 57, 60], // F3 A3 C4
  [48, 52, 55], // C3 E3 G3
  [55, 59, 62], // G3 B3 D4
];
const roots = [45, 41, 36, 43]; // bas kökleri (A2 F2 C2 G2)

/// [bpm] hızında 8 ölçülük döngü üretir. [yogunluk] 0..1: 1 tam grup, düşük = sade.
Float64List muzik({required double bpm, required double yogunluk, required bool lead, required double kickGain}) {
  final beat = 60 / bpm;
  final loop = beat * 4 * 8; // 8 ölçü
  final tail = beat * 2; // kuyruk: döngü başına eklenir
  final song = Float64List(((loop + tail) * rate).round());

  final k = kick(), c = clap(), h = hat(), ho = hat(open: true);
  for (var bar = 0; bar < 8; bar++) {
    final t0 = bar * 4 * beat;
    final ci = bar ~/ 2;
    // Pedal
    mixIn(song, pad(chords[ci], 4 * beat + 0.2), t0, 0.9);
    for (var b = 0; b < 4; b++) {
      final tb = t0 + b * beat;
      // Kick: dört vuruş (yoğunluk düşükse 1. ve 3.)
      if (yogunluk > 0.5 || b % 2 == 0) mixIn(song, k, tb, kickGain);
      // Klap: 2 ve 4
      if (yogunluk > 0.4 && b % 2 == 1) mixIn(song, c, tb, 0.55);
      // Hi-hat: sekizlikler; vuruş arası açık
      mixIn(song, h, tb, 0.35 * yogunluk);
      mixIn(song, b == 3 ? ho : h, tb + beat / 2, (b == 3 ? 0.3 : 0.28) * yogunluk);
      // Bas: sekizlikler, vuruşlarda kök, aralarda oktav
      final root = roots[ci];
      mixIn(song, bass(root, beat / 2 * 0.95), tb, 0.55);
      mixIn(song, bass(b == 3 ? root + 7 : root + 12, beat / 2 * 0.8), tb + beat / 2, 0.38);
    }
    // Arpej: onaltılıklar (akor sesleri + oktav)
    if (lead) {
      final tones = [...chords[ci].map((m) => m + 12), chords[ci][1] + 24];
      for (var s = 0; s < 16; s++) {
        final note = tones[[0, 1, 2, 3, 2, 1, 2, 3, 0, 1, 2, 3, 2, 1, 3, 2][s] % tones.length];
        mixIn(song, pluck(note), t0 + s * beat / 4, 0.3 * (s % 4 == 0 ? 1.15 : 0.8));
      }
    }
  }
  var mixed = song;
  if (lead) mixed = echo(song, beat * 0.75, 0.32, 3);

  // Kuyruğu başa ekle: kesintisiz döngü.
  final n = (loop * rate).round();
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    out[i] = mixed[i];
  }
  for (var i = n; i < mixed.length; i++) {
    out[i - n] += mixed[i];
  }
  // Yumuşak sınırlayıcı + normalizasyon
  var peak = 1e-9;
  for (final v in out) {
    peak = math.max(peak, v.abs());
  }
  for (var i = 0; i < n; i++) {
    final v = out[i] / peak * 1.25;
    out[i] = (v / (1 + v.abs() * 0.6)) * 0.85;
  }
  return out;
}

void write(String name, Float64List x) {
  final data = ByteData(44 + x.length * 2);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + x.length * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, x.length * 2, Endian.little);
  for (var i = 0; i < x.length; i++) {
    data.setInt16(44 + i * 2, (x[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  File('assets/audio/$name.wav').writeAsBytesSync(data.buffer.asUint8List());
  stdout.writeln('$name.wav  ${(x.length / rate).toStringAsFixed(1)} sn');
}

void main() {
  // Menü: yavaş, pedal ve arpej öne çıkar, sade vurmalı.
  write('muzik_menu', muzik(bpm: 108, yogunluk: 0.55, lead: true, kickGain: 0.8));
  // Oyun: daha hızlı ama sade (arpejsiz): kalabalık sesinin altında nabız gibi çalar.
  write('muzik_oyun', muzik(bpm: 124, yogunluk: 0.7, lead: false, kickGain: 0.7));
}
