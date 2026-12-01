// Bir .glb modelinin animasyonundan tek bir anı, modelin duruşu olarak kalıcı yazar.
//
// Hazır modellerin "dinlenme" duruşu çoğu zaman doğal değil (bacaklar açık, kollar
// yanda). Oyunda hareketi bizim fizik kemiklerimiz verdiği için modelin kendi
// animasyonuna gerek yok; ama animasyonun bir anındaki doğal duruş (ör. ayının arka
// ayakları üstünde durması) işe yarar. Bu araç o anı düğümlerin varsayılan dönüşüne
// yazar ve isterseniz animasyonları siler (dosya küçülür).
//
// Kullanım: dart run tools/glbpose.dart girdi.glb çıktı.glb "<animasyon adı>" <saniye> [--keep-anims]

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

void main(List<String> args) {
  final bytes = File(args[0]).readAsBytesSync();
  final animName = args[2];
  final time = double.parse(args[3]);
  final keep = args.contains('--keep-anims');
  final bd = ByteData.sublistView(bytes);
  final jsonLen = bd.getUint32(12, Endian.little);
  final j = jsonDecode(utf8.decode(bytes.sublist(20, 20 + jsonLen))) as Map<String, dynamic>;
  final rest = bytes.sublist(20 + jsonLen);
  final bin = ByteData.sublistView(Uint8List.fromList(rest.sublist(8)));
  final views = (j['bufferViews'] as List).cast<Map<String, dynamic>>();
  final accs = (j['accessors'] as List).cast<Map<String, dynamic>>();

  List<List<double>> read(int a) {
    final acc = accs[a];
    final v = views[acc['bufferView'] as int];
    final comps = const {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[acc['type']]!;
    final ct = acc['componentType'] as int;
    final size = const {5126: 4, 5123: 2, 5121: 1, 5122: 2, 5120: 1}[ct]!;
    final stride = v['byteStride'] as int? ?? comps * size;
    final base = (v['byteOffset'] as int? ?? 0) + (acc['byteOffset'] as int? ?? 0);
    final norm = acc['normalized'] == true;
    return [
      for (var i = 0; i < (acc['count'] as int); i++)
        [
          for (var c = 0; c < comps; c++)
            switch (ct) {
              5126 => bin.getFloat32(base + i * stride + c * 4, Endian.little),
              5122 => bin.getInt16(base + i * stride + c * 2, Endian.little) / (norm ? 32767 : 1),
              5123 => bin.getUint16(base + i * stride + c * 2, Endian.little) / (norm ? 65535 : 1),
              5120 => bin.getInt8(base + i * stride + c) / (norm ? 127 : 1),
              _ => bin.getUint8(base + i * stride + c) / (norm ? 255 : 1),
            },
        ],
    ];
  }

  final anims = (j['animations'] as List? ?? const []).cast<Map<String, dynamic>>();
  final anim = anims.firstWhere((a) => a['name'] == animName,
      orElse: () => throw 'Animasyon yok: $animName. Var olanlar: ${anims.map((a) => a['name']).toList()}');
  final samplers = (anim['samplers'] as List).cast<Map<String, dynamic>>();
  final nodes = (j['nodes'] as List).cast<Map<String, dynamic>>();
  var set = 0;
  for (final ch in (anim['channels'] as List).cast<Map<String, dynamic>>()) {
    final target = ch['target'] as Map<String, dynamic>;
    final path = target['path'] as String;
    if (!const ['translation', 'rotation', 'scale'].contains(path)) continue;
    final smp = samplers[ch['sampler'] as int];
    final times = read(smp['input'] as int).map((e) => e[0]).toList();
    var out = read(smp['output'] as int);
    if (smp['interpolation'] == 'CUBICSPLINE') {
      out = [for (var i = 0; i < times.length; i++) out[i * 3 + 1]]; // değer (teğetler atlanır)
    }
    // [time] anındaki değer: iki anahtar arasında doğrusal (dönüşte normalize).
    var k = 0;
    while (k < times.length - 1 && times[k + 1] <= time) {
      k++;
    }
    var value = out[k];
    if (k < times.length - 1 && time > times[k]) {
      final t = (time - times[k]) / (times[k + 1] - times[k]);
      var b = out[k + 1];
      if (path == 'rotation') {
        final dot = [for (var c = 0; c < 4; c++) value[c] * b[c]].reduce((x, y) => x + y);
        if (dot < 0) b = b.map((e) => -e).toList();
      }
      value = [for (var c = 0; c < value.length; c++) value[c] + (b[c] - value[c]) * t];
      if (path == 'rotation') {
        final l = math.sqrt(value.map((e) => e * e).reduce((x, y) => x + y));
        value = value.map((e) => e / l).toList();
      }
    }
    final n = nodes[target['node'] as int];
    n.remove('matrix');
    n[path] = value;
    set++;
  }
  if (!keep) {
    j.remove('animations');
  }

  var jb = utf8.encode(jsonEncode(j));
  jb = Uint8List.fromList([...jb, ...List.filled((4 - jb.length % 4) % 4, 0x20)]);
  final total = 12 + 8 + jb.length + rest.length;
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
    ..add(rest);
  File(args[1]).writeAsBytesSync(o.toBytes());
  stdout.writeln('${args[1]}: "$animName" ${time}s duruşu yazıldı ($set kanal)'
      '${keep ? '' : ', animasyonlar silindi'} (animasyon verisi dosyada kalır; küçültme ayrı)');
}
