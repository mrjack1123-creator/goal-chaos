import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

import 'kits.dart';

/// Hazır insan modelinin (CC0, Quaternius) ten dokusunu takım formasıyla boyar.
///
/// `tools/kitmask.dart` modelin UV haritasında her pikselin hangi bölgeye ait
/// olduğunu (ten, forma, şerit, şort, şort kenarı, çorap, çorap bandı, krampon)
/// çıkarır. Burada o bölgeler takım renkleriyle boyanır; ten bölgesi dokunun
/// kendisi kalır. Forma ve şort düz renktir (bol kumaş katmanı kas gölgesi taşımaz),
/// çoraplarda baldır gölgesi hafifçe kalır. Bol formanın kendi dokusu ([shirtPanel]) sırt
/// numarasını taşır.
class KitTexture {
  KitTexture._();

  static const skin = 0, shirt = 1, trim = 2, shorts = 3, shortsTrim = 4, sock = 5, sockBand = 6, boot = 7;

  /// Kol teni (kalecide uzun kol) ve el (kalecide eldiven).
  static const armSkin = 8, hand = 9;

  static Uint8List? _mask;
  static int _maskSize = 0;
  static final Map<String, (Uint8List, int, int)> _skins = {};

  static Future<(Uint8List, int, int)> _skinPixels(String asset) async {
    final hit = _skins[asset];
    if (hit != null) return hit;
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final img = (await codec.getNextFrame()).image;
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
    final r = (bytes.buffer.asUint8List(), img.width, img.height);
    img.dispose();
    return _skins[asset] = r;
  }

  /// Forma, şort ve krampon katmanının şerit dokusu (RGBA, 8×64; `tools/kitcloth.dart`).
  /// Sütunlar: gövde, kol (satır: kol ucuna yakınlık), şort (0 paça, 1 bel), yaka şeridi,
  /// krampon (0 taban), boş ×3.
  static (Uint8List, int, int) cloth(Kit kit, ui.Color boots, {bool keeper = false}) {
    const w = 8, h = 64;
    final out = Uint8List(w * h * 4);
    List<int> rgb(ui.Color c) => [(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round()];
    final shirtC = rgb(kit.shirt), trimC = rgb(kit.trim), shortsC = rgb(kit.shorts), bootC = rgb(boots);
    const soleC = [34, 34, 38];
    for (var y = 0; y < h; y++) {
      final v = (y + 0.5) / h;
      final cols = [
        shirtC,
        v > 0.86 && !keeper ? trimC : shirtC, // kol ağzı şeridi (kalecide uzun kol: şerit yok)
        v < 0.09 ? trimC : shortsC, // paça şeridi
        trimC, // yaka
        v < 0.16 ? soleC : bootC, // krampon tabanı koyu
        shirtC,
        shirtC,
        shirtC,
      ];
      for (var x = 0; x < w; x++) {
        final o = (y * w + x) * 4;
        out[o] = cols[x][0];
        out[o + 1] = cols[x][1];
        out[o + 2] = cols[x][2];
        out[o + 3] = 255;
      }
    }
    return (out, w, h);
  }

  /// Formanın gövde dokusu (`tools/kitcloth.dart` ile aynı ölçüler): u, gövdeyi saran bir şerit
  /// (0.25–0.75 sırt, kalanı ön; yatay konum x ile doğrusal, yarı genişlik [panelHalfW] m),
  /// v boy oranı [panelY0]–[panelY1] arası.
  static const panelHalfW = 0.26, panelY0 = 0.47, panelY1 = 0.89;

  /// Model boyu (m) ve numaranın ortasının boy oranı (kürek kemikleri hizası).
  static const _modelH = 1.82, _numberY = 0.68;

  /// Arkadan bakınca numara doğru okunsun (model içe aktarılırken bir eksen aynalanıyor).
  static const _mirrorNumber = true;

  /// Blok rakam (7 parça) içinde mi? [x], [y] cm, rakam kutusu 13×25 cm, kalınlık 4.2 cm.
  static bool _inDigit(int d, double x, double y) {
    const w = 13.0, h = 25.0, t = 4.2;
    if (x < 0 || x > w || y < 0 || y > h) return false;
    const segs = ['abcdef', 'bc', 'abged', 'abgcd', 'fgbc', 'afgcd', 'afgedc', 'abc', 'abcdefg', 'abcdfg'];
    bool box(double x0, double x1, double y0, double y1) => x >= x0 && x <= x1 && y >= y0 && y <= y1;
    if (d == 1) return box(w / 2 - t / 2, w / 2 + t / 2, 0, h) || box(w / 2 - t * 1.4, w / 2, h - t, h); // ortada
    for (final s in segs[d].split('')) {
      final hit = switch (s) {
        'a' => box(0, w, h - t, h),
        'd' => box(0, w, 0, t),
        'g' => box(0, w, h / 2 - t / 2, h / 2 + t / 2),
        'f' => box(0, t, h / 2, h),
        'b' => box(w - t, w, h / 2, h),
        'e' => box(0, t, 0, h / 2),
        _ => box(w - t, w, 0, h / 2), // c
      };
      if (hit) return true;
    }
    return false;
  }

  /// Sırtta ([x] cm sırt ortasından yana, [y] cm numaranın altından yukarı) numara var mı?
  static bool _inNumber(List<int> digits, double x, double y) {
    const dw = 13.0, gap = 2.5;
    final total = digits.length * dw + (digits.length - 1) * gap;
    final lx = x + total / 2;
    for (var i = 0; i < digits.length; i++) {
      if (_inDigit(digits[i], lx - i * (dw + gap), y)) return true;
    }
    return false;
  }

  /// Formanın gövde dokusu (RGBA, [size]×[size]): takım rengi, sırtta [number].
  static (Uint8List, int) shirtPanel(Kit kit, {int? number, int size = 512}) {
    List<int> rgb(ui.Color c) => [(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round()];
    final shirtC = rgb(kit.shirt);
    // Numara rengi: şerit rengi formayla yeterince ayrışıyorsa o, yoksa beyaz ya da koyu.
    final shirtL = kit.shirt.computeLuminance(), trimL = kit.trim.computeLuminance();
    final numC = (trimL - shirtL).abs() > 0.25
        ? rgb(kit.trim)
        : (shirtL > 0.45 ? const [24, 26, 32] : const [250, 250, 250]);
    final digits = number == null ? const <int>[] : '$number'.split('').map(int.parse).toList();
    final out = Uint8List(size * size * 4);
    const cmPerU = panelHalfW * 4 * 100, cmPerV = (panelY1 - panelY0) * _modelH * 100;
    for (var py = 0; py < size; py++) {
      for (var px = 0; px < size; px++) {
        var a = 0.0;
        if (digits.isNotEmpty) {
          // 4 alt örnek: kenarlar yumuşak.
          for (final (ox, oy) in const [(0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75)]) {
            final u = (px + ox) / size, v = (py + oy) / size;
            var x = (u - 0.5) * cmPerU;
            if (_mirrorNumber) x = -x;
            final y = (v - (_numberY - panelY0) / (panelY1 - panelY0)) * cmPerV + 12.5;
            if (_inNumber(digits, x, y)) a += 0.25;
          }
        }
        final o = (py * size + px) * 4;
        for (var c = 0; c < 3; c++) {
          out[o + c] = (shirtC[c] + (numC[c] - shirtC[c]) * a).round();
        }
        out[o + 3] = 255;
      }
    }
    return (out, size);
  }

  /// [kit] renklerinde, [skinAsset] tenli doku pikselleri (RGBA, [size]×[size]).
  static Future<(Uint8List, int)> build(Kit kit, ui.Color boots,
      {String skinAsset = 'assets/models/skin_male_dark.png', int size = 1024, bool keeper = false}) async {
    if (_mask == null) {
      final m = await rootBundle.load('assets/models/player_male_kitmask.bin');
      _mask = m.buffer.asUint8List();
      _maskSize = math.sqrt(_mask!.length).round(); // kare harita (512 ya da 1024)
    }
    final mask = _mask!, ms = _maskSize;
    final (src, sw, sh) = await _skinPixels(skinAsset);
    final out = Uint8List(size * size * 4);

    List<int> rgb(ui.Color c) => [(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round()];
    final colors = <int, List<int>>{
      shirt: rgb(kit.shirt),
      trim: rgb(kit.trim),
      shorts: rgb(kit.shorts),
      shortsTrim: rgb(kit.trim),
      sock: rgb(kit.socks),
      sockBand: rgb(kit.trim),
      boot: rgb(boots),
      // Kaleci: uzun kollu forma, turuncu-beyaz eldiven.
      if (keeper) armSkin: rgb(kit.shirt),
      if (keeper) hand: const [255, 122, 26],
    };

    for (var y = 0; y < size; y++) {
      final sy = y * sh ~/ size, my = y * ms ~/ size;
      for (var x = 0; x < size; x++) {
        final si = (sy * sw + x * sw ~/ size) * 4;
        final o = (y * size + x) * 4;
        final r = mask[my * ms + x * ms ~/ size]; // 8 ve 9 kaleci dışında ten kalır
        final c = colors[r];
        if (c == null) {
          out[o] = src[si];
          out[o + 1] = src[si + 1];
          out[o + 2] = src[si + 2];
        } else {
          // Çoraplarda dokudaki aydınlık-gölge hafifçe kalır (baldır biçimi); forma ve şort
          // bol kumaş katmanında: orada kas gölgesi olmaz, düz renk.
          final lum = (src[si] * 0.3 + src[si + 1] * 0.59 + src[si + 2] * 0.11) / 150.0;
          final k = r == sock || r == sockBand ? lum.clamp(0.88, 1.06) : 1.0;
          out[o] = (c[0] * k).round().clamp(0, 255);
          out[o + 1] = (c[1] * k).round().clamp(0, 255);
          out[o + 2] = (c[2] * k).round().clamp(0, 255);
        }
        out[o + 3] = 255;
      }
    }
    return (out, size);
  }
}
