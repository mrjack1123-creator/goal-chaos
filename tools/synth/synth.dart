// Inkick ses efektlerini kodla üretir (lisans sorunu olmasın diye).
// Çalıştırma: dart run tools/synth/synth.dart
// Çıktı: assets/audio/*.wav (16 bit, mono, 22050 Hz)

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const rate = 22050;
final rng = math.Random(42);

Float64List buf(double seconds) => Float64List((seconds * rate).round());

double noise() => rng.nextDouble() * 2 - 1;

/// Tek kutuplu alçak geçiren süzgeç.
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

/// Bant geçiren (biquad).
Float64List bandpass(Float64List x, double f, double q) {
  final w = 2 * math.pi * f / rate, alpha = math.sin(w) / (2 * q);
  final b0 = alpha, b2 = -alpha, a0 = 1 + alpha, a1 = -2 * math.cos(w), a2 = 1 - alpha;
  final y = Float64List(x.length);
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  for (var i = 0; i < x.length; i++) {
    final v = (b0 * x[i] + b2 * x2 - a1 * y1 - a2 * y2) / a0;
    x2 = x1;
    x1 = x[i];
    y2 = y1;
    y1 = v;
    y[i] = v;
  }
  return y;
}

Float64List normalize(Float64List x, [double peak = 0.9]) {
  var m = 1e-9;
  for (final v in x) {
    m = math.max(m, v.abs());
  }
  return Float64List.fromList([for (final v in x) v / m * peak]);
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
  File('assets/audio/$name.wav')
    ..createSync(recursive: true)
    ..writeAsBytesSync(data.buffer.asUint8List());
  stdout.writeln('assets/audio/$name.wav  ${(x.length / rate).toStringAsFixed(2)} sn');
}

/// Vuruş: alçak, kısa bir "tok" + deri sesi.
Float64List kick() {
  final x = buf(0.25);
  var ph = 0.0;
  for (var i = 0; i < x.length; i++) {
    final t = i / rate;
    final f = 50 + 90 * math.exp(-t * 30);
    ph += 2 * math.pi * f / rate;
    x[i] = math.sin(ph) * math.exp(-t * 18) + noise() * 0.5 * math.exp(-t * 90);
  }
  return normalize(lowpass(x, 2500));
}

/// Direk: metalik "tınn" (uyumsuz harmonikler, uzun sönüm).
Float64List post() {
  final x = buf(1.4);
  const fs = [523.0, 1347.0, 2213.0, 3011.0, 4170.0];
  const amps = [1.0, 0.6, 0.45, 0.3, 0.2];
  const decay = [3.0, 4.0, 5.5, 7.0, 9.0];
  for (var i = 0; i < x.length; i++) {
    final t = i / rate;
    var v = 0.0;
    for (var k = 0; k < fs.length; k++) {
      v += amps[k] * math.sin(2 * math.pi * fs[k] * t) * math.exp(-t * decay[k]);
    }
    x[i] = v + noise() * 0.6 * math.exp(-t * 120);
  }
  return normalize(x, 0.8);
}

/// File: hışırtılı "şuşş".
Float64List net() {
  final x = buf(0.6);
  for (var i = 0; i < x.length; i++) {
    final t = i / rate;
    x[i] = noise() * (1 - math.exp(-t * 80)) * math.exp(-t * 7);
  }
  return normalize(bandpass(x, 2600, 0.7), 0.7);
}

/// Kaleci yakalaması: eldiven şaplağı.
Float64List glove() {
  final x = buf(0.2);
  for (var i = 0; i < x.length; i++) {
    final t = i / rate;
    x[i] = noise() * math.exp(-t * 45) + math.sin(2 * math.pi * 170 * t) * 0.8 * math.exp(-t * 30);
  }
  return normalize(lowpass(x, 1800));
}

/// Hakem düdüğü: titreşimli tiz ses.
Float64List whistle() {
  final x = buf(0.7);
  var ph = 0.0;
  for (var i = 0; i < x.length; i++) {
    final t = i / rate;
    final f = 2900 + 40 * math.sin(2 * math.pi * 6 * t);
    ph += 2 * math.pi * f / rate;
    final env = math.min(1.0, t * 40) * math.min(1.0, (0.7 - t) * 12);
    final trill = 0.65 + 0.35 * math.sin(2 * math.pi * 22 * t);
    x[i] = math.sin(ph) * env * trill + noise() * 0.05 * env;
  }
  return normalize(x, 0.6);
}

/// Kalabalık uğultusu: döngüye uygun (uçları birbirine yumuşakça bağlanır).
Float64List crowdLoop() {
  const sec = 8.0;
  final x = buf(sec);
  for (var i = 0; i < x.length; i++) {
    x[i] = noise();
  }
  var y = lowpass(x, 700);
  y = highpass(y, 120);
  // Yavaş dalgalanan kalabalık hacmi.
  for (var i = 0; i < y.length; i++) {
    final t = i / rate;
    y[i] *= 0.75 + 0.25 * math.sin(2 * math.pi * t / sec * 2) * math.sin(2 * math.pi * t / sec * 3 + 1);
  }
  // Döngü dikişini yumuşat: son 0.5 sn'yi başa karıştır.
  final fade = (0.5 * rate).round();
  for (var i = 0; i < fade; i++) {
    final a = i / fade;
    y[i] = y[i] * a + y[y.length - fade + i] * (1 - a);
  }
  return normalize(Float64List.sublistView(y, 0, y.length - fade), 0.5);
}

/// Gol tezahüratı: kabaran kalabalık + "uuu" sesleri.
Float64List cheer() {
  final x = buf(3.2);
  for (var i = 0; i < x.length; i++) {
    x[i] = noise();
  }
  var y = bandpass(x, 900, 0.5);
  final voices = bandpass(x, 420, 3);
  for (var i = 0; i < y.length; i++) {
    final t = i / rate;
    final env = math.min(1.0, t * 3) * math.exp(-math.max(0, t - 1.2) * 1.3);
    y[i] = (y[i] + voices[i] * 1.5) * env;
  }
  return normalize(y, 0.85);
}

/// "Ooo!": kıl payı kaçan topa kalabalığın iç çekişi (aşağı kayan ünlü).
Float64List ooh() {
  final x = buf(1.6);
  for (var i = 0; i < x.length; i++) {
    x[i] = noise();
  }
  final y = Float64List(x.length);
  // Zamanla değişen biçimlendirici: biçimlendirici frekansı 520→330 Hz.
  for (var seg = 0; seg < 16; seg++) {
    final a = seg * x.length ~/ 16, b = (seg + 1) * x.length ~/ 16;
    final f = 520 - 190 * seg / 15;
    final part = bandpass(Float64List.sublistView(x, a, b), f, 4);
    for (var i = a; i < b; i++) {
      y[i] = part[i - a];
    }
  }
  for (var i = 0; i < y.length; i++) {
    final t = i / rate;
    y[i] *= math.min(1.0, t * 6) * math.exp(-t * 1.6);
  }
  return normalize(lowpass(y, 1500), 0.8);
}

/// Yeni top açıldı: iki notalı parlak "pling".
Float64List pling() {
  final x = buf(0.6);
  for (var i = 0; i < x.length; i++) {
    final t = i / rate;
    final n1 = math.sin(2 * math.pi * 880 * t) * math.exp(-t * 8);
    final t2 = math.max(0.0, t - 0.09);
    final n2 = t > 0.09 ? math.sin(2 * math.pi * 1318.5 * t2) * math.exp(-t2 * 7) : 0.0;
    x[i] = n1 * 0.6 + n2;
  }
  return normalize(x, 0.6);
}

// ---------- Boss sesleri ----------

/// Testere dişi dalga (ses telleri gibi zengin).
double saw(double phase) => 2 * (phase - phase.floorToDouble()) - 1;

/// Hırıltılı, titreşimli ses: [f0] Hz'den [f1] Hz'ye, [rough] pürüz (genlik titreşimi).
Float64List growlTone(double seconds, double f0, double f1, {double rough = 0.5, double breath = 0.3,
    double attack = 0.15, double cutoff = 900}) {
  final x = buf(seconds);
  var ph = 0.0;
  for (var i = 0; i < x.length; i++) {
    final t = i / rate, u = t / seconds;
    final f = f0 + (f1 - f0) * u + 6 * math.sin(2 * math.pi * 5.5 * t);
    ph += f / rate;
    final am = 1 - rough * 0.5 * (1 + math.sin(2 * math.pi * 23 * t + 3 * math.sin(2 * math.pi * 7 * t)));
    final env = math.min(1.0, t / attack) * math.pow(1 - u, 0.7);
    x[i] = (saw(ph) * am + noise() * breath) * env;
  }
  var y = lowpass(x, cutoff);
  y = lowpass(y, cutoff * 1.3);
  return y;
}

/// Ayı kükremesi: yükselip alçalan, ağızdan gelen derin bir ses.
Float64List roar() {
  final a = growlTone(1.6, 95, 70, rough: 0.6, breath: 0.45, attack: 0.18, cutoff: 1100);
  final b = bandpass(a, 420, 1.2);
  return normalize(Float64List.fromList([for (var i = 0; i < a.length; i++) a[i] + b[i] * 1.5]), 0.95);
}

/// Trol homurtusu: çok kalın, yuvarlanan bir hırıltı.
Float64List growl() => normalize(growlTone(1.8, 58, 48, rough: 0.8, breath: 0.25, attack: 0.25, cutoff: 600), 0.95);

/// Tıslama (timsah, kertenkele): yükselen, sonra sönen keskin hışırtı.
Float64List hiss({double seconds = 1.2}) {
  final x = buf(seconds);
  for (var i = 0; i < x.length; i++) {
    final t = i / rate, u = t / seconds;
    x[i] = noise() * math.min(1.0, t / 0.06) * math.pow(1 - u, 1.5);
  }
  final y = bandpass(highpass(x, 2200), 5200, 0.8);
  return normalize(y, 0.8);
}

/// Kertenkele cıvıltısı: üç kısa, art arda tıslama ve dil şaklaması.
Float64List chatter() {
  final x = buf(0.9);
  for (final (start, len) in const [(0.0, 0.16), (0.24, 0.12), (0.42, 0.3)]) {
    final h = hiss(seconds: len);
    final o = (start * rate).round();
    for (var i = 0; i < h.length && o + i < x.length; i++) {
      x[o + i] += h[i];
    }
  }
  return normalize(x, 0.8);
}

/// Zürafa burun sesi: kısa, havalı bir "pöf".
Float64List snort() {
  final x = buf(0.5);
  for (var i = 0; i < x.length; i++) {
    final t = i / rate;
    final env = math.min(1.0, t / 0.02) * math.exp(-t * 9);
    x[i] = noise() * env + 0.4 * math.sin(2 * math.pi * 130 * t) * env;
  }
  return normalize(bandpass(x, 900, 1.5), 0.8);
}

/// Ayının inlemesi (gol yedi): aşağı kayan, üzgün bir "ıııh".
Float64List groan() => normalize(bandpass(growlTone(1.2, 140, 70, rough: 0.3, breath: 0.2, attack: 0.1, cutoff: 1400), 500, 0.9), 0.9);

/// Timsah çene çarpması: iki sert "tak".
Float64List snap() {
  final x = buf(0.45);
  for (final start in const [0.0, 0.16]) {
    final o = (start * rate).round();
    for (var i = 0; i < 1500 && o + i < x.length; i++) {
      final t = i / rate;
      x[o + i] += (noise() * 0.7 + math.sin(2 * math.pi * 1800 * t) * 0.5) * math.exp(-t * 90);
    }
  }
  return normalize(highpass(x, 400), 0.9);
}

/// Trolün yere tepinmesi: iki derin gümleme.
Float64List stomp() {
  final x = buf(0.9);
  for (final start in const [0.0, 0.38]) {
    final o = (start * rate).round();
    for (var i = 0; o + i < x.length && i < rate * 0.45; i++) {
      final t = i / rate;
      final f = 55 * math.exp(-t * 3);
      x[o + i] += math.sin(2 * math.pi * f * t) * math.exp(-t * 9) + noise() * 0.3 * math.exp(-t * 40);
    }
  }
  return normalize(lowpass(x, 400), 0.95);
}

void main() {
  write('kick', kick());
  write('post', post());
  write('net', net());
  write('glove', glove());
  write('whistle', whistle());
  write('crowd', crowdLoop());
  write('cheer', cheer());
  write('ooh', ooh());
  write('pling', pling());
  // Boss'lar: giriş ve gol yiyince.
  write('roar', roar());
  write('growl', growl());
  write('hiss', hiss());
  write('chatter', chatter());
  write('snort', snort());
  write('groan', groan());
  write('snap', snap());
  write('stomp', stomp());
}
