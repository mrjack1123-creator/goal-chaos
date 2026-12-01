// İnsan modelinin dokusu (UV) üzerinde forma bölgelerini çıkarır.
// Her köşe, en çok bağlı olduğu kemiğe ve dinlenme duruşundaki yüksekliğine göre
// bir bölgeye ayrılır (ten, forma, yaka/kol şeridi, şort, şort kenarı, çorap, çorap
// bandı, krampon). Üçgenler UV uzayında boyanır; sonuç N×N baytlık bir bölge
// haritasıdır (her bayt bir bölge numarası). Oyun bu haritayla takım renklerinde
// doku üretir.
//
// Kullanım: dart run tools/kitmask.dart model.gltf mesh_adı çıktı_kitmask.bin [N=512]

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

// Bölge numaraları (lib/game/kit_texture.dart ile aynı olmalı).
const skin = 0, shirt = 1, trim = 2, shorts = 3, shortsTrim = 4, sock = 5, sockBand = 6, boot = 7;
// Kol teni (kalecide uzun kol olur) ve el (kalecide eldiven olur).
const armSkin = 8, hand = 9;

void main(List<String> args) {
  final file = File(args[0]);
  final meshName = args[1];
  final out = File(args[2]);
  final n = args.length > 3 ? int.parse(args[3]) : 512;
  final dir = file.parent.path;
  final j = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final buffers = [
    for (final b in j['buffers'] as List) File('$dir/${b['uri']}').readAsBytesSync(),
  ];
  final views = (j['bufferViews'] as List).cast<Map<String, dynamic>>();
  final accs = (j['accessors'] as List).cast<Map<String, dynamic>>();

  List<double> floats(int a) {
    final acc = accs[a];
    final v = views[acc['bufferView'] as int];
    final comps = const {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[acc['type']]!;
    final count = acc['count'] as int;
    final ct = acc['componentType'] as int;
    final size = const {5126: 4, 5123: 2, 5121: 1, 5125: 4}[ct]!;
    final stride = v['byteStride'] as int? ?? comps * size;
    final base = (v['byteOffset'] as int? ?? 0) + (acc['byteOffset'] as int? ?? 0);
    final bd = ByteData.sublistView(buffers[v['buffer'] as int]);
    final norm = acc['normalized'] == true;
    final res = <double>[];
    for (var i = 0; i < count; i++) {
      for (var c = 0; c < comps; c++) {
        final o = base + i * stride + c * size;
        final double x = switch (ct) {
          5126 => bd.getFloat32(o, Endian.little),
          5123 => bd.getUint16(o, Endian.little) / (norm ? 65535 : 1),
          5121 => bd.getUint8(o) / (norm ? 255 : 1),
          _ => bd.getUint32(o, Endian.little).toDouble(),
        };
        res.add(x);
      }
    }
    return res;
  }

  final mesh = (j['meshes'] as List).firstWhere((m) => m['name'] == meshName) as Map;
  final prim = (mesh['primitives'] as List).first as Map;
  final attrs = prim['attributes'] as Map;
  final pos = floats(attrs['POSITION'] as int);
  final uv = floats(attrs['TEXCOORD_0'] as int);
  final jn = floats(attrs['JOINTS_0'] as int);
  final wt = floats(attrs['WEIGHTS_0'] as int);
  final idx = floats(prim['indices'] as int).map((e) => e.round()).toList();
  final skinDef = (j['skins'] as List).first as Map;
  final jointNames = [
    for (final i in skinDef['joints'] as List) (j['nodes'] as List)[i as int]['name'] as String,
  ];
  final vc = pos.length ~/ 3;

  // Model boyu ve eksenler (dinlenme duruşu, metre).
  var minY = 1e9, maxY = -1e9;
  for (var v = 0; v < vc; v++) {
    minY = math.min(minY, pos[v * 3 + 1]);
    maxY = math.max(maxY, pos[v * 3 + 1]);
  }
  final h = maxY - minY;
  double y01(int v) => (pos[v * 3 + 1] - minY) / h;

  String dom(int v) {
    var best = 0;
    for (var k = 1; k < 4; k++) {
      if (wt[v * 4 + k] > wt[v * 4 + best]) best = k;
    }
    return jointNames[jn[v * 4 + best].round()];
  }

  // Kolda omuzdan uzaklık: üst kol köşelerinin |x| aralığı.
  var armMin = 1e9, armMax = -1e9;
  for (var v = 0; v < vc; v++) {
    final d = dom(v);
    if (d.startsWith('upperarm') || d.startsWith('lowerarm') || d.startsWith('hand')) {
      final ax = pos[v * 3].abs();
      armMin = math.min(armMin, ax);
      armMax = math.max(armMax, ax);
    }
  }
  final armLen = armMax - armMin;

  // Köşe başına: kol mu (ve omuzdan uzaklık), bacak/gövde mi (ve yükseklik), ayak mı, baş mı.
  // Bölge piksel başına bu değerlerin üçgen içinde ara değeriyle seçilir: çizgiler düz ve keskin.
  final kind = List<int>.filled(vc, 0); // 0 gövde/bacak, 1 kol, 2 ayak, 3 baş
  final armT = List<double>.filled(vc, 0);
  final handV = List<double>.filled(vc, 0); // 1: el ya da parmak kemiğine bağlı
  for (var v = 0; v < vc; v++) {
    final d = dom(v);
    if (d.startsWith('upperarm') || d.startsWith('lowerarm') || d.startsWith('hand') ||
        RegExp(r'^(index|middle|ring|pinky|thumb)').hasMatch(d)) {
      kind[v] = 1;
      armT[v] = (pos[v * 3].abs() - armMin) / armLen;
      if (d.startsWith('hand') || RegExp(r'^(index|middle|ring|pinky|thumb)').hasMatch(d)) handV[v] = 1;
    } else if (d.startsWith('foot') || d.startsWith('ball')) {
      kind[v] = 2;
    } else if (d == 'Head' || d.startsWith('neck')) {
      kind[v] = 3; // baş ve boyun
    }
  }
  int regionAt(int k, double y, double t, double hd) {
    // Kol: bol formanın kolu (tools/kitcloth.dart) bu dokuyu kullanır; düz renk (şerit kol ağzında tırtıklı görünüyordu).
    if (k == 1) return t < 0.235 ? shirt : (hd > 0.5 ? hand : armSkin);
    if (k == 2) return boot;
    if (k == 3) return skin;
    if (y > 0.50) return shirt; // bol formanın eteği şortun üstüne biner
    if (y > 0.405) return shorts; // altı (paça şeridi dahil) bol şort katmanında: deride iz kalmasın
    if (y > 0.29) return skin;
    if (y > 0.275) return sockBand;
    if (y > 0.065) return sock;
    return boot;
  }


  // UV uzayında üçgen boyama (her üçgen, köşelerinin çoğunluk bölgesiyle).
  final map = Uint8List(n * n);
  final painted = List<bool>.filled(n * n, false); // üçgen kapladı mı (boş alan genişletmede ayrılır)
  for (var t = 0; t < idx.length; t += 3) {
    final a = idx[t], b = idx[t + 1], c = idx[t + 2];
    // Üçgenin türü: köşelerin çoğunluğu (kol/gövde karışık üçgenlerde dikiş olmasın).
    final ka = kind[a], kb = kind[b], kc = kind[c];
    final k = (ka == kb || ka == kc) ? ka : (kb == kc ? kb : ka);
    final xs = [uv[a * 2] * n, uv[b * 2] * n, uv[c * 2] * n];
    final ys = [uv[a * 2 + 1] * n, uv[b * 2 + 1] * n, uv[c * 2 + 1] * n];
    final x0 = xs.reduce(math.min).floor().clamp(0, n - 1), x1 = xs.reduce(math.max).ceil().clamp(0, n - 1);
    final y0 = ys.reduce(math.min).floor().clamp(0, n - 1), y1 = ys.reduce(math.max).ceil().clamp(0, n - 1);
    double edge(double ax, double ay, double bx, double by, double px, double py) =>
        (bx - ax) * (py - ay) - (by - ay) * (px - ax);
    final area = edge(xs[0], ys[0], xs[1], ys[1], xs[2], ys[2]);
    if (area.abs() < 1e-9) continue;
    for (var py = y0; py <= y1; py++) {
      for (var px = x0; px <= x1; px++) {
        final cx = px + 0.5, cy = py + 0.5;
        // Kenarlara yarım piksel pay: UV adaları arasında boşluk kalmasın.
        final w0 = edge(xs[1], ys[1], xs[2], ys[2], cx, cy) / area;
        final w1 = edge(xs[2], ys[2], xs[0], ys[0], cx, cy) / area;
        final w2 = 1 - w0 - w1;
        const e = -0.02;
        if (w0 >= e && w1 >= e && w2 >= e) {
          final yy = w0 * y01(a) + w1 * y01(b) + w2 * y01(c);
          final tt = w0 * armT[a] + w1 * armT[b] + w2 * armT[c];
          final hh = w0 * handV[a] + w1 * handV[b] + w2 * handV[c];
          map[py * n + px] = regionAt(k, yy, tt, hh);
          painted[py * n + px] = true;
        }
      }
    }
  }
  // Boyanmamış piksellere en yakın boyanmış bölgeyi taşı (doku süzgeci kenarda ten göstermesin).
  for (var pass = 0; pass < 4; pass++) {
    final copy = Uint8List.fromList(map);
    final newly = List<bool>.filled(n * n, false);
    for (var y = 1; y < n - 1; y++) {
      for (var x = 1; x < n - 1; x++) {
        final i = y * n + x;
        if (copy[i] != skin || painted[i]) continue;
        for (final o in [1, -1, n, -n]) {
          if (copy[i + o] != skin || painted[i + o]) {
            map[i] = copy[i + o];
            newly[i] = true;
            break;
          }
        }
      }
    }
    for (var i = 0; i < n * n; i++) {
      if (newly[i]) painted[i] = true;
    }
  }

  out
    ..createSync(recursive: true)
    ..writeAsBytesSync(map);
  final counts = List.filled(10, 0);
  for (final r in map) {
    counts[r]++;
  }
  stdout.writeln('${out.path}: ${n}x$n, boy ${h.toStringAsFixed(2)} m, köşe $vc, bölgeler (ten, forma, şerit, '
      'şort, şort kenarı, çorap, çorap bandı, krampon, kol teni, el; piksel) = $counts');
}
