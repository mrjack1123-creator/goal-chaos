// Bir .glb modelini küçültür: dokuları yeniden boyutlandırır, animasyonları ve artık
// kullanılmayan veriyi atar.
//
// flutter_scene derlemede her dokuyu sıkıştırılmamış piksel olarak saklar (2048² bir
// doku ≈ 16 MB). Oyunun boyutunu asıl belirleyen doku çözünürlüğüdür.
//
// Resim küçültme Windows'un System.Drawing kütüphanesiyle (PowerShell) yapılır; saydam
// resimler PNG, diğerleri JPEG (kalite 90) kalır.
//
// Kullanım: dart run tools/glbslim.dart girdi.glb çıktı.glb [--max=1024] [--normal-max=512]
//           [--strip-anims]

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

void main(List<String> args) {
  int opt(String name, int def) =>
      args.where((a) => a.startsWith('--$name=')).map((a) => int.parse(a.split('=')[1])).firstOrNull ?? def;
  final maxSize = opt('max', 1024), normalMax = opt('normal-max', 512);
  final stripAnims = args.contains('--strip-anims');

  final bytes = File(args[0]).readAsBytesSync();
  final bd = ByteData.sublistView(bytes);
  final jsonLen = bd.getUint32(12, Endian.little);
  final j = jsonDecode(utf8.decode(bytes.sublist(20, 20 + jsonLen))) as Map<String, dynamic>;
  final binStart = 20 + jsonLen + 8;
  final bin = Uint8List.sublistView(bytes, binStart, binStart + bd.getUint32(20 + jsonLen, Endian.little));
  final views = (j['bufferViews'] as List).cast<Map<String, dynamic>>();
  final accs = (j['accessors'] as List? ?? []).cast<Map<String, dynamic>>();

  if (stripAnims) j.remove('animations');

  // Kullanılan erişimciler (accessor): ağlar, deriler (skin), kalan animasyonlar.
  final usedAcc = <int>{};
  for (final m in (j['meshes'] as List? ?? []).cast<Map<String, dynamic>>()) {
    for (final p in (m['primitives'] as List).cast<Map<String, dynamic>>()) {
      usedAcc.addAll((p['attributes'] as Map).values.cast<int>());
      if (p['indices'] != null) usedAcc.add(p['indices'] as int);
      for (final t in (p['targets'] as List? ?? []).cast<Map>()) {
        usedAcc.addAll(t.values.cast<int>());
      }
    }
  }
  for (final s in (j['skins'] as List? ?? []).cast<Map<String, dynamic>>()) {
    if (s['inverseBindMatrices'] != null) usedAcc.add(s['inverseBindMatrices'] as int);
  }
  for (final a in (j['animations'] as List? ?? []).cast<Map<String, dynamic>>()) {
    for (final smp in (a['samplers'] as List).cast<Map<String, dynamic>>()) {
      usedAcc
        ..add(smp['input'] as int)
        ..add(smp['output'] as int);
    }
  }
  final accList = usedAcc.toList()..sort();
  final accMap = {for (var i = 0; i < accList.length; i++) accList[i]: i};

  // Normal haritası olarak kullanılan resimler (daha küçük boyuta inebilir).
  final textures = (j['textures'] as List? ?? []).cast<Map<String, dynamic>>();
  final normalImages = <int>{};
  for (final m in (j['materials'] as List? ?? []).cast<Map<String, dynamic>>()) {
    final n = m['normalTexture'] as Map?;
    if (n != null) normalImages.add(textures[n['index'] as int]['source'] as int);
  }

  // Malzemelerin kullandığı resimler; kullanılmayanlar (ör. eski parlaklık haritaları) 1×1 olur.
  final usedImages = <int>{};
  void scanTex(Object? o) {
    if (o is Map) {
      if (o['index'] is int && o.length <= 4 && (o.containsKey('texCoord') || o.length <= 3)) {
        final ti = o['index'] as int;
        if (ti < textures.length) usedImages.add(textures[ti]['source'] as int);
      }
      o.values.forEach(scanTex);
    } else if (o is List) {
      o.forEach(scanTex);
    }
  }
  scanTex(j['materials']);
  // 1×1 saydam PNG.
  final tinyPng = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

  // Yeni ikili blok: yalnızca kullanılan görünümler (bufferView), sırayla.
  final out = BytesBuilder();
  void pad() {
    while (out.length % 4 != 0) {
      out.addByte(0);
    }
  }

  final newViews = <Map<String, dynamic>>[];
  final viewMap = <int, int>{};
  int copyView(int vi) => viewMap.putIfAbsent(vi, () {
        final v = Map<String, dynamic>.from(views[vi]);
        final off = v['byteOffset'] as int? ?? 0, len = v['byteLength'] as int;
        pad();
        v['byteOffset'] = out.length;
        v['buffer'] = 0;
        out.add(bin.sublist(off, off + len));
        newViews.add(v);
        return newViews.length - 1;
      });

  final newAccs = <Map<String, dynamic>>[];
  for (final ai in accList) {
    final a = Map<String, dynamic>.from(accs[ai]);
    if (a['bufferView'] != null) a['bufferView'] = copyView(a['bufferView'] as int);
    newAccs.add(a);
  }

  // Resimler: küçült ve yeni görünüm olarak ekle.
  final tmp = Directory.systemTemp.createTempSync('glbslim');
  final images = (j['images'] as List? ?? []).cast<Map<String, dynamic>>();
  for (var i = 0; i < images.length; i++) {
    final im = images[i];
    final vi = im['bufferView'] as int?;
    if (vi == null) continue;
    final v = views[vi];
    final off = v['byteOffset'] as int? ?? 0, len = v['byteLength'] as int;
    if (!usedImages.contains(i)) {
      pad();
      newViews.add({'buffer': 0, 'byteOffset': out.length, 'byteLength': tinyPng.length});
      out.add(tinyPng);
      im['bufferView'] = newViews.length - 1;
      im['mimeType'] = 'image/png';
      stdout.writeln('  resim $i: kullanılmıyor, atıldı (${(len / 1024).round()} KB)');
      continue;
    }
    final src = File('${tmp.path}/in$i');
    src.writeAsBytesSync(bin.sublist(off, off + len));
    final size = normalImages.contains(i) ? normalMax : maxSize;
    final res = Process.runSync('powershell', [
      '-NoProfile',
      '-Command',
      '''
Add-Type -AssemblyName System.Drawing
\$img = [System.Drawing.Image]::FromFile('${src.path}')
\$s = [Math]::Min(1.0, $size / [Math]::Max(\$img.Width, \$img.Height))
\$w = [int][Math]::Max(1, [Math]::Round(\$img.Width * \$s)); \$h = [int][Math]::Max(1, [Math]::Round(\$img.Height * \$s))
\$alpha = [System.Drawing.Image]::IsAlphaPixelFormat(\$img.PixelFormat)
\$fmt = if (\$alpha) { [System.Drawing.Imaging.PixelFormat]::Format32bppArgb } else { [System.Drawing.Imaging.PixelFormat]::Format24bppRgb }
\$bmp = New-Object System.Drawing.Bitmap(\$w, \$h, \$fmt)
\$g = [System.Drawing.Graphics]::FromImage(\$bmp)
\$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
\$g.DrawImage(\$img, 0, 0, \$w, \$h)
\$img.Dispose()
if (\$alpha) { \$bmp.Save('${src.path}.out', [System.Drawing.Imaging.ImageFormat]::Png); 'png' }
else {
  \$codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { \$_.MimeType -eq 'image/jpeg' }
  \$ep = New-Object System.Drawing.Imaging.EncoderParameters(1)
  \$ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]90)
  \$bmp.Save('${src.path}.out', \$codec, \$ep); 'jpg'
}
"\$w x \$h"
''',
    ]);
    final lines = (res.stdout as String).trim().split(RegExp(r'\s*\n\s*'));
    if (res.exitCode != 0 || lines.isEmpty || !File('${src.path}.out').existsSync()) {
      stderr.writeln('resim $i küçültülemedi, olduğu gibi kalıyor: ${res.stderr}');
      im['bufferView'] = copyView(vi);
      continue;
    }
    final data = File('${src.path}.out').readAsBytesSync();
    pad();
    newViews.add({'buffer': 0, 'byteOffset': out.length, 'byteLength': data.length});
    out.add(data);
    im['bufferView'] = newViews.length - 1;
    im['mimeType'] = lines.first == 'png' ? 'image/png' : 'image/jpeg';
    stdout.writeln('  resim $i: ${(len / 1024).round()} KB → ${(data.length / 1024).round()} KB (${lines.last})');
  }
  tmp.deleteSync(recursive: true);

  // Erişimci sıralarını yeni listeye göre düzelt.
  for (final m in (j['meshes'] as List? ?? []).cast<Map<String, dynamic>>()) {
    for (final p in (m['primitives'] as List).cast<Map<String, dynamic>>()) {
      final at = p['attributes'] as Map<String, dynamic>;
      for (final k in at.keys.toList()) {
        at[k] = accMap[at[k]];
      }
      if (p['indices'] != null) p['indices'] = accMap[p['indices']];
      for (final t in (p['targets'] as List? ?? []).cast<Map<String, dynamic>>()) {
        for (final k in t.keys.toList()) {
          t[k] = accMap[t[k]];
        }
      }
    }
  }
  for (final s in (j['skins'] as List? ?? []).cast<Map<String, dynamic>>()) {
    if (s['inverseBindMatrices'] != null) s['inverseBindMatrices'] = accMap[s['inverseBindMatrices']];
  }
  for (final a in (j['animations'] as List? ?? []).cast<Map<String, dynamic>>()) {
    for (final smp in (a['samplers'] as List).cast<Map<String, dynamic>>()) {
      smp['input'] = accMap[smp['input']];
      smp['output'] = accMap[smp['output']];
    }
  }
  j['accessors'] = newAccs;
  j['bufferViews'] = newViews;
  pad();
  final binBytes = out.toBytes();
  j['buffers'] = [
    {'byteLength': binBytes.length},
  ];

  var jb = utf8.encode(jsonEncode(j));
  jb = Uint8List.fromList([...jb, ...List.filled((4 - jb.length % 4) % 4, 0x20)]);
  final total = 12 + 8 + jb.length + 8 + binBytes.length;
  final o = BytesBuilder()
    ..add((ByteData(12)
          ..setUint32(0, 0x46546C67, Endian.little)
          ..setUint32(4, 2, Endian.little)
          ..setUint32(8, total, Endian.little))
        .buffer
        .asUint8List())
    ..add((ByteData(8)
          ..setUint32(0, jb.length, Endian.little)
          ..setUint32(4, 0x4E4F534A, Endian.little))
        .buffer
        .asUint8List())
    ..add(jb)
    ..add((ByteData(8)
          ..setUint32(0, binBytes.length, Endian.little)
          ..setUint32(4, 0x004E4942, Endian.little))
        .buffer
        .asUint8List())
    ..add(binBytes);
  File(args[1]).writeAsBytesSync(o.toBytes());
  stdout.writeln('${args[1]}: ${(bytes.length / 1e6).toStringAsFixed(1)} MB → ${(total / 1e6).toStringAsFixed(1)} MB');
}
