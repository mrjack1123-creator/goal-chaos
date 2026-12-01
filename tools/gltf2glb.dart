// .gltf (+ .bin + resimler) dosyasını tek bir .glb dosyasına paketler.
// Kullanım: dart run tools/gltf2glb.dart girdi.gltf cikti.glb [--drop-images=desen1,desen2]
// --drop-images ile adı verilen desenleri içeren resimler (ör. Normal, Roughness)
// pakete konmaz ve onlara bağlı malzeme yuvaları kaldırılır (dosya küçülür).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

void main(List<String> args) {
  final input = File(args[0]);
  final output = File(args[1]);
  final drops = args
      .where((a) => a.startsWith('--drop-images='))
      .expand((a) => a.substring('--drop-images='.length).split(','))
      .where((s) => s.isNotEmpty)
      .toList();
  final dir = input.parent.path;
  final gltf = jsonDecode(input.readAsStringSync()) as Map<String, dynamic>;

  final bin = BytesBuilder();
  void pad4() {
    while (bin.length % 4 != 0) {
      bin.addByte(0);
    }
  }

  // 1) Var olan tamponlar: hepsi tek bir ikili blokta, sırayla.
  final buffers = (gltf['buffers'] as List).cast<Map<String, dynamic>>();
  final offsets = <int>[];
  for (final b in buffers) {
    pad4();
    offsets.add(bin.length);
    bin.add(File('$dir/${b['uri']}').readAsBytesSync());
  }
  for (final v in (gltf['bufferViews'] as List).cast<Map<String, dynamic>>()) {
    final bi = v['buffer'] as int;
    v['byteOffset'] = (v['byteOffset'] as int? ?? 0) + offsets[bi];
    v['buffer'] = 0;
  }

  // 2) Resimler: bufferView olarak gömülür; istenmeyenler atılır.
  final images = (gltf['images'] as List? ?? const []).cast<Map<String, dynamic>>();
  final dropped = <int>{};
  final views = (gltf['bufferViews'] as List).cast<Map<String, dynamic>>();
  for (var i = 0; i < images.length; i++) {
    final img = images[i];
    final uri = img['uri'] as String?;
    if (uri == null) continue;
    if (drops.any((d) => uri.contains(d))) {
      dropped.add(i);
      continue;
    }
    var file = File('$dir/${Uri.decodeComponent(uri)}');
    // Bazı paketlerde dosya adı gltf'tekinden farklı (ör. "_png" eki); yakın adı dene.
    if (!file.existsSync()) {
      final alt = Uri.decodeComponent(uri).replaceAll('_png.png', '.png');
      file = File('$dir/$alt');
    }
    final bytes = file.readAsBytesSync();
    pad4();
    views.add({'buffer': 0, 'byteOffset': bin.length, 'byteLength': bytes.length});
    bin.add(bytes);
    img.remove('uri');
    img['bufferView'] = views.length - 1;
    img['mimeType'] = 'image/png';
  }

  // Atılan resimlere bağlı dokuları ve malzeme yuvalarını kaldır.
  if (dropped.isNotEmpty) {
    final textures = (gltf['textures'] as List? ?? const []).cast<Map<String, dynamic>>();
    final deadTex = <int>{
      for (var t = 0; t < textures.length; t++)
        if (dropped.contains(textures[t]['source'])) t,
    };
    for (final m in (gltf['materials'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      bool dead(Object? slot) => slot is Map && deadTex.contains(slot['index']);
      if (dead(m['normalTexture'])) m.remove('normalTexture');
      if (dead(m['occlusionTexture'])) m.remove('occlusionTexture');
      final pbr = m['pbrMetallicRoughness'] as Map<String, dynamic>?;
      if (pbr != null) {
        if (dead(pbr['metallicRoughnessTexture'])) pbr.remove('metallicRoughnessTexture');
        if (dead(pbr['baseColorTexture'])) pbr.remove('baseColorTexture');
      }
    }
    // Atılan resimleri boş bir 1x1 yerine koymak yerine dokuyu geçersiz bırakmamak için
    // resim listesini olduğu gibi tutup kaynağı ilk sağlam resme yönlendir.
    final keep = [for (var i = 0; i < images.length; i++) if (!dropped.contains(i)) i];
    for (final t in textures) {
      if (dropped.contains(t['source']) && keep.isNotEmpty) t['source'] = keep.first;
    }
    for (final i in dropped) {
      if (keep.isEmpty) break;
      images[i] = Map<String, dynamic>.from(images[keep.first]);
    }
  }

  pad4();
  final binBytes = bin.toBytes();
  gltf['buffers'] = [
    {'byteLength': binBytes.length},
  ];

  var jsonBytes = utf8.encode(jsonEncode(gltf));
  final jsonPad = (4 - jsonBytes.length % 4) % 4;
  jsonBytes = Uint8List.fromList([...jsonBytes, ...List.filled(jsonPad, 0x20)]);

  final total = 12 + 8 + jsonBytes.length + 8 + binBytes.length;
  final out = BytesBuilder();
  final header = ByteData(12)
    ..setUint32(0, 0x46546C67, Endian.little) // "glTF"
    ..setUint32(4, 2, Endian.little)
    ..setUint32(8, total, Endian.little);
  out.add(header.buffer.asUint8List());
  final jh = ByteData(8)
    ..setUint32(0, jsonBytes.length, Endian.little)
    ..setUint32(4, 0x4E4F534A, Endian.little); // "JSON"
  out.add(jh.buffer.asUint8List());
  out.add(jsonBytes);
  final bh = ByteData(8)
    ..setUint32(0, binBytes.length, Endian.little)
    ..setUint32(4, 0x004E4942, Endian.little); // "BIN\0"
  out.add(bh.buffer.asUint8List());
  out.add(binBytes);
  output
    ..createSync(recursive: true)
    ..writeAsBytesSync(out.toBytes());
  stdout.writeln('${output.path}: ${(total / 1024 / 1024).toStringAsFixed(1)} MB'
      '${dropped.isEmpty ? '' : ' (${dropped.length} resim atıldı)'}');
}
