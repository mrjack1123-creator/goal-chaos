// Hazır .glb modellerini flutter_scene'in içe aktarabileceği hale getirir.
//
// - KHR_materials_pbrSpecularGlossiness (eski malzeme biçimi) → standart metal/pürüzlülük:
//   diffuse doku/rengi temel renk olur, metallik 0, pürüzlülük = 1 - parlaklık.
// - Bu uzantı "zorunlu uzantılar" listesinden çıkarılır.
//
// - İsteğe bağlı: --no-normals (normal haritalarını kaldırır; kenarlarda beyaz parlama yapıyorsa),
//   --roughness=0.9 (bütün malzemelerin pürüzlülüğü; parlak lekeleri azaltır),
//   --drop-mesh=sword,shield (adında bu sözcükler geçen ağları gizler; ör. silahlar).
//
// Kullanım: dart run tools/glbfix.dart girdi.glb çıktı.glb [--no-normals] [--roughness=0.9] [--drop-mesh=sword]

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

void main(List<String> args) {
  final bytes = File(args[0]).readAsBytesSync();
  final bd = ByteData.sublistView(bytes);
  final jsonLen = bd.getUint32(12, Endian.little);
  final j = jsonDecode(utf8.decode(bytes.sublist(20, 20 + jsonLen))) as Map<String, dynamic>;
  final rest = bytes.sublist(20 + jsonLen); // BIN bölümü olduğu gibi kalır

  const sg = 'KHR_materials_pbrSpecularGlossiness';
  var changed = 0;
  for (final m in (j['materials'] as List? ?? const []).cast<Map<String, dynamic>>()) {
    final ext = (m['extensions'] as Map<String, dynamic>?)?[sg] as Map<String, dynamic>?;
    if (ext == null) continue;
    final pbr = (m['pbrMetallicRoughness'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    if (ext['diffuseTexture'] != null) pbr['baseColorTexture'] = ext['diffuseTexture'];
    if (ext['diffuseFactor'] != null) pbr['baseColorFactor'] = ext['diffuseFactor'];
    pbr['metallicFactor'] = 0;
    pbr['roughnessFactor'] = 1 - ((ext['glossinessFactor'] as num?)?.toDouble() ?? 0.3);
    pbr.remove('metallicRoughnessTexture');
    m['pbrMetallicRoughness'] = pbr;
    (m['extensions'] as Map).remove(sg);
    if ((m['extensions'] as Map).isEmpty) m.remove('extensions');
    changed++;
  }
  final noNormals = args.contains('--no-normals');
  final rough = args.where((a) => a.startsWith('--roughness=')).map((a) => double.parse(a.split('=')[1])).firstOrNull;
  for (final m in (j['materials'] as List? ?? const []).cast<Map<String, dynamic>>()) {
    if (noNormals) m.remove('normalTexture');
    if (rough != null) {
      final pbr = (m['pbrMetallicRoughness'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      pbr['roughnessFactor'] = rough;
      pbr['metallicFactor'] = 0;
      pbr.remove('metallicRoughnessTexture');
      m['pbrMetallicRoughness'] = pbr;
    }
  }
  final dropMesh = args
      .where((a) => a.startsWith('--drop-mesh='))
      .expand((a) => a.split('=')[1].split(','))
      .map((e) => e.toLowerCase())
      .toList();
  if (dropMesh.isNotEmpty) {
    final meshes = (j['meshes'] as List).cast<Map<String, dynamic>>();
    for (final n in (j['nodes'] as List).cast<Map<String, dynamic>>()) {
      final mi = n['mesh'] as int?;
      if (mi == null) continue;
      final name = (meshes[mi]['name'] as String? ?? '').toLowerCase();
      if (dropMesh.any(name.contains)) {
        n.remove('mesh');
        n.remove('skin');
        stdout.writeln('  ağ gizlendi: ${meshes[mi]['name']}');
      }
    }
  }
  for (final key in ['extensionsUsed', 'extensionsRequired']) {
    final l = j[key] as List?;
    if (l == null) continue;
    l.remove(sg);
    if (l.isEmpty) j.remove(key);
  }

  var jb = utf8.encode(jsonEncode(j));
  jb = Uint8List.fromList([...jb, ...List.filled((4 - jb.length % 4) % 4, 0x20)]);
  final total = 12 + 8 + jb.length + rest.length;
  final out = BytesBuilder()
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
  File(args[1]).writeAsBytesSync(out.toBytes());
  stdout.writeln('${args[1]}: $changed malzeme çevrildi, ${(total / 1e6).toStringAsFixed(1)} MB');
}
