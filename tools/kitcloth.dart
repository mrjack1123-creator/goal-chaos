// İnsan modeline bol kesimli forma ve şort katmanı ekler.
//
// Hazır modelde forma yalnızca derinin üstüne boyanıyordu: vücuda tayt gibi
// yapışıyor, kaslar kumaşın altından görünüyordu. Bu araç gövde ağından forma ve
// şort bölgelerini alır, dışarı doğru şişirir, belden aşağı göğüs hizasından
// sarkıtır (forma salık durur), kol ve paça ağızlarını genişletir ve yüzeyi
// yumuşatır (kas çizgileri kaybolur). Yeni katman aynı iskelete bağlıdır, yani
// oyuncuyla birlikte hareket eder.
//
// Formanın gövdesi ve kolları kendi dokusunu kullanır (KitTexture.shirtPanel: renk ve sırt
// numarası). Yaka, şort ve krampon küçük bir şerit dokudan gelir (KitTexture.cloth):
//   8 sütun: gövde, kol (v: kol ucuna yakınlık), şort (v: 0 paça, 1 bel), yaka şeridi, krampon (v: 0 taban).
//
// Kullanım: dart run tools/kitcloth.dart girdi.glb çıktı.glb

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

// Bölge sınırları (tools/kitmask.dart ile aynı, model boyuna oranla).
const collarTop = 0.835; // bu hizadan yukarısı (omuz üstü) boyna yakın oturur
const shirtHem = 0.505; // forma eteği (şortun üstüne biner)
const chestY = 0.71; // göğüs hizası: forma buradan aşağı sarkar
const shortsTop = 0.565; // şort beli (formanın içinde kalır)
const shortsHem = 0.385; // şort paçası
const sleeveEnd = 0.23; // kol boyunca omuzdan uzaklık

void main(List<String> args) {
  final bytes = File(args[0]).readAsBytesSync();
  final out = File(args[1]);
  final bd = ByteData.sublistView(bytes);
  final jsonLen = bd.getUint32(12, Endian.little);
  final j = jsonDecode(utf8.decode(bytes.sublist(20, 20 + jsonLen))) as Map<String, dynamic>;
  final binStart = 20 + jsonLen + 8;
  final binLen = bd.getUint32(20 + jsonLen, Endian.little);
  final bin = Uint8List.sublistView(bytes, binStart, binStart + binLen);
  final nodes = (j['nodes'] as List).cast<Map<String, dynamic>>();
  if (nodes.any((n) => n['name'] == 'Kit')) {
    stderr.writeln('Bu dosyada forma katmanı zaten var. Katmansız (özgün) dosyayı girdi olarak verin.');
    exit(1);
  }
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
    final b = ByteData.sublistView(bin);
    final norm = acc['normalized'] == true;
    final res = <double>[];
    for (var i = 0; i < count; i++) {
      for (var c = 0; c < comps; c++) {
        final o = base + i * stride + c * size;
        res.add(switch (ct) {
          5126 => b.getFloat32(o, Endian.little),
          5123 => b.getUint16(o, Endian.little) / (norm ? 65535 : 1),
          5121 => b.getUint8(o) / (norm ? 255 : 1),
          _ => b.getUint32(o, Endian.little).toDouble(),
        });
      }
    }
    return res;
  }

  final bodyNodeIdx = nodes.indexWhere((n) => n['name'] == 'SuperHero_Male');
  final bodyNode = nodes[bodyNodeIdx];
  final mesh = (j['meshes'] as List)[bodyNode['mesh'] as int] as Map;
  final prim = (mesh['primitives'] as List).first as Map;
  final attrs = prim['attributes'] as Map;
  final pos = floats(attrs['POSITION'] as int);
  final nrm = floats(attrs['NORMAL'] as int);
  final jn = floats(attrs['JOINTS_0'] as int);
  final wt = floats(attrs['WEIGHTS_0'] as int);
  final idx = floats(prim['indices'] as int).map((e) => e.round()).toList();
  final skinDef = (j['skins'] as List)[bodyNode['skin'] as int] as Map;
  final jointNames = [for (final i in skinDef['joints'] as List) nodes[i as int]['name'] as String];
  final vc = pos.length ~/ 3;

  var minY = 1e9, maxY = -1e9;
  for (var v = 0; v < vc; v++) {
    minY = math.min(minY, pos[v * 3 + 1]);
    maxY = math.max(maxY, pos[v * 3 + 1]);
  }
  final h = maxY - minY;
  final cm = h / 180; // 1 santimetre (model birimiyle, 1.80 m'lik boya göre)
  double y01(int v) => (pos[v * 3 + 1] - minY) / h;

  String dom(int v) {
    var best = 0;
    for (var k = 1; k < 4; k++) {
      if (wt[v * 4 + k] > wt[v * 4 + best]) best = k;
    }
    return jointNames[jn[v * 4 + best].round()];
  }

  final fingers = RegExp(r'^(index|middle|ring|pinky|thumb)');
  var armMin = 1e9, armMax = -1e9;
  final kind = List<int>.filled(vc, 0); // 0 gövde/bacak, 1 kol, 2 ayak, 3 baş
  for (var v = 0; v < vc; v++) {
    final d = dom(v);
    if (d.startsWith('upperarm') || d.startsWith('lowerarm') || d.startsWith('hand') || fingers.hasMatch(d)) {
      kind[v] = 1;
      armMin = math.min(armMin, pos[v * 3].abs());
      armMax = math.max(armMax, pos[v * 3].abs());
    } else if (d.startsWith('foot') || d.startsWith('ball')) {
      kind[v] = 2;
    } else if (d == 'Head' || d.startsWith('neck')) {
      kind[v] = 3; // baş ve boyun: forma yakası boynun dibinde biter
    }
  }
  double armT(int v) => (pos[v * 3].abs() - armMin) / (armMax - armMin);

  // Aynı yerdeki köşeleri (UV dikişleri) birleştir: yumuşatma ve şişirme dikişte yırtılmasın.
  final weldOf = List<int>.filled(vc, 0);
  final weldKey = <String, int>{};
  var wc = 0;
  for (var v = 0; v < vc; v++) {
    final key = '${(pos[v * 3] / 1e-5).round()},${(pos[v * 3 + 1] / 1e-5).round()},${(pos[v * 3 + 2] / 1e-5).round()}';
    weldOf[v] = weldKey.putIfAbsent(key, () => wc++);
  }

  // Vücudu incelt: aşırı kas kabartılarını yumuşat (baş, eller, ayaklar yerinde kalır).
  {
    final fixed = List<bool>.filled(wc, false);
    for (var v = 0; v < vc; v++) {
      final d = dom(v);
      if (d == 'Head' || d.startsWith('hand') || fingers.hasMatch(d) || kind[v] == 2) fixed[weldOf[v]] = true;
    }
    final wp = List<double>.filled(wc * 3, 0);
    for (var v = 0; v < vc; v++) {
      for (var c = 0; c < 3; c++) {
        wp[weldOf[v] * 3 + c] = pos[v * 3 + c];
      }
    }
    final wnb = List.generate(wc, (_) => <int>{});
    for (var t = 0; t < idx.length; t += 3) {
      for (var e = 0; e < 3; e++) {
        final a = weldOf[idx[t + e]], b = weldOf[idx[t + (e + 1) % 3]];
        wnb[a].add(b);
        wnb[b].add(a);
      }
    }
    for (var it = 0; it < 8; it++) {
      final q = List<double>.from(wp);
      for (var w = 0; w < wc; w++) {
        if (fixed[w] || wnb[w].isEmpty) continue;
        for (final c in const [0, 2]) { // yalnızca yatayda: boy ve çizgiler (çorap bandı) yerinde kalsın
          var sum = 0.0;
          for (final o in wnb[w]) {
            sum += q[o * 3 + c];
          }
          wp[w * 3 + c] = q[w * 3 + c] + 0.5 * (sum / wnb[w].length - q[w * 3 + c]);
        }
      }
    }
    // Yeni normaller (yüzey alanına göre), eski normal yönünde.
    final fn = List<double>.filled(wc * 3, 0);
    for (var t = 0; t < idx.length; t += 3) {
      final a = weldOf[idx[t]], b = weldOf[idx[t + 1]], c = weldOf[idx[t + 2]];
      final ux = wp[b * 3] - wp[a * 3], uy = wp[b * 3 + 1] - wp[a * 3 + 1], uz = wp[b * 3 + 2] - wp[a * 3 + 2];
      final vx = wp[c * 3] - wp[a * 3], vy = wp[c * 3 + 1] - wp[a * 3 + 1], vz = wp[c * 3 + 2] - wp[a * 3 + 2];
      final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      for (final k in [a, b, c]) {
        fn[k * 3] += nx;
        fn[k * 3 + 1] += ny;
        fn[k * 3 + 2] += nz;
      }
    }
    for (var v = 0; v < vc; v++) {
      final w = weldOf[v];
      if (fixed[w]) continue;
      final l = math.sqrt(fn[w * 3] * fn[w * 3] + fn[w * 3 + 1] * fn[w * 3 + 1] + fn[w * 3 + 2] * fn[w * 3 + 2]);
      if (l < 1e-12) continue;
      final dot = fn[w * 3] * nrm[v * 3] + fn[w * 3 + 1] * nrm[v * 3 + 1] + fn[w * 3 + 2] * nrm[v * 3 + 2];
      final sg = dot < 0 ? -1.0 : 1.0;
      for (var c = 0; c < 3; c++) {
        pos[v * 3 + c] = wp[w * 3 + c];
        nrm[v * 3 + c] = sg * fn[w * 3 + c] / l;
      }
    }
    // Dosyadaki gövde konum ve normallerini güncelle.
    void writeVec3(int a, List<double> data) {
      final acc = accs[a];
      final view = views[acc['bufferView'] as int];
      if (acc['componentType'] != 5126) throw 'beklenmeyen tür';
      final stride = view['byteStride'] as int? ?? 12;
      final b0 = (view['byteOffset'] as int? ?? 0) + (acc['byteOffset'] as int? ?? 0);
      final b = ByteData.sublistView(bin);
      for (var i = 0; i < data.length ~/ 3; i++) {
        for (var c = 0; c < 3; c++) {
          b.setFloat32(b0 + i * stride + c * 4, data[i * 3 + c], Endian.little);
        }
      }
    }

    writeVec3(attrs['POSITION'] as int, pos);
    writeVec3(attrs['NORMAL'] as int, nrm);
  }

  // Gövdenin dikey ekseni (göğüs hizasında ön-arka orta nokta).
  var zSum = 0.0, zN = 0;
  for (var v = 0; v < vc; v++) {
    if (kind[v] == 0 && (y01(v) - chestY).abs() < 0.03) {
      zSum += pos[v * 3 + 2];
      zN++;
    }
  }
  final cz = zSum / zN;
  const sectors = 48;
  int sectorOf(double x, double z) => (((math.atan2(z - cz, x) / (2 * math.pi)) + 1) * sectors).floor() % sectors;
  final chestR = List<double>.filled(sectors, 0);
  for (var v = 0; v < vc; v++) {
    final y = y01(v);
    if (kind[v] != 0 || y < shirtHem || y > chestY + 0.05) continue; // göğüs ile etek arasındaki en geniş çevre
    final x = pos[v * 3], z = pos[v * 3 + 2];
    final s = sectorOf(x, z);
    chestR[s] = math.max(chestR[s], math.sqrt(x * x + (z - cz) * (z - cz)));
  }

  final layers = <Map<String, Object>>[];

  // Önü bul: ayak parmakları (ball) topuktan (foot) öndedir.
  var zBall = 0.0, nBall = 0, zFoot = 0.0, nFoot = 0;
  for (var v = 0; v < vc; v++) {
    final d = dom(v);
    if (d.startsWith('ball')) {
      zBall += pos[v * 3 + 2];
      nBall++;
    } else if (d.startsWith('foot')) {
      zFoot += pos[v * 3 + 2];
      nFoot++;
    }
  }
  final front = zBall / nBall > zFoot / nFoot ? 1.0 : -1.0;
  // Forma gövde dokusunun ölçüleri (lib/game/kit_texture.dart, KitTexture.panel* ile aynı).
  final panelHalfW = 0.26 / 1.82 * h;
  const panelY0 = 0.47, panelY1 = 0.89;

  // Formanın eteği bacağa değil kalçaya bağlı: bacak kalkınca etek onunla çekilmesin.
  final pelvisJ = jointNames.indexOf('pelvis');
  int skirtJoint(int j, bool shirt) => shirt && jointNames[j].startsWith('thigh') ? pelvisJ : j;

  // Bir katman: [take] köşesi seçer, [offset] dışa şişirme (cm), [drape] sarkıtma,
  // [uvOf] şerit dokudaki yer.
  void layer({
    required bool Function(int v) take,
    required double Function(int v) offset,
    required bool drape,
    bool stripUv = true,
    bool panelUv = false,
    double? hemY01,
    String group = 'Kit',
    required (double, double) Function(int v) uvOf,
  }) {
    final tris = <int>[];
    for (var t = 0; t < idx.length; t += 3) {
      if (take(idx[t]) && take(idx[t + 1]) && take(idx[t + 2])) tris.addAll(idx.sublist(t, t + 3));
    }
    // Katmanın köşeleri (özgün indeksle) ve birleşik noktaları.
    final verts = tris.toSet().toList()..sort();
    final local = {for (var i = 0; i < verts.length; i++) verts[i]: i};
    final welds = verts.map((v) => weldOf[v]).toSet().toList();
    final wl = {for (var i = 0; i < welds.length; i++) welds[i]: i};
    final n = welds.length;
    final p = List<double>.filled(n * 3, 0), orig = List<double>.filled(n * 3, 0);
    final nn = List<double>.filled(n * 3, 0);
    final rep = List<int>.filled(n, 0);
    for (final v in verts) {
      final w = wl[weldOf[v]]!;
      rep[w] = v;
      for (var c = 0; c < 3; c++) {
        orig[w * 3 + c] = pos[v * 3 + c];
        nn[w * 3 + c] += nrm[v * 3 + c];
      }
    }
    for (var w = 0; w < n; w++) {
      final l = math.sqrt(nn[w * 3] * nn[w * 3] + nn[w * 3 + 1] * nn[w * 3 + 1] + nn[w * 3 + 2] * nn[w * 3 + 2]);
      for (var c = 0; c < 3; c++) {
        nn[w * 3 + c] /= l;
      }
    }
    // Komşuluk ve açık kenarlar (etek, yaka, kol ağzı).
    final nb = List.generate(n, (_) => <int>{});
    final edgeUse = <int, int>{};
    for (var t = 0; t < tris.length; t += 3) {
      for (var e = 0; e < 3; e++) {
        final a = wl[weldOf[tris[t + e]]]!, b = wl[weldOf[tris[t + (e + 1) % 3]]]!;
        nb[a].add(b);
        nb[b].add(a);
        final k = a < b ? a * n + b : b * n + a;
        edgeUse[k] = (edgeUse[k] ?? 0) + 1;
      }
    }
    final edgeNb = List.generate(n, (_) => <int>{});
    edgeUse.forEach((k, c) {
      if (c == 1) {
        edgeNb[k ~/ n].add(k % n);
        edgeNb[k % n].add(k ~/ n);
      }
    });

    // Açık kenarları düz kes (üçgen sınırı tırtıklı görünüyordu): kol ağzı kola dik bir düzlemde,
    // etek / paça / krampon ağzı yatay.
    final sleeveX = armMin + sleeveEnd * (armMax - armMin);
    void snapEdges(List<double> q) {
      for (var w = 0; w < n; w++) {
        if (edgeNb[w].isEmpty) continue;
        final v = rep[w];
        if (kind[v] == 1) {
          q[w * 3] = q[w * 3].sign * sleeveX;
        } else if (hemY01 != null && (y01(v) - hemY01).abs() < 0.1) {
          q[w * 3 + 1] = minY + hemY01 * h;
        }
      }
    }

    // 1) Dışa şişir.
    for (var w = 0; w < n; w++) {
      final o = offset(rep[w]) * cm;
      for (var c = 0; c < 3; c++) {
        p[w * 3 + c] = orig[w * 3 + c] + nn[w * 3 + c] * o;
      }
    }
    // 2) Sarkıt: göğüs hizasının altında kumaş en geniş çevreden düz aşağı düşer (kalçada çıkıntı yapmaz).
    if (drape) {
      for (var w = 0; w < n; w++) {
        final v = rep[w];
        if (kind[v] != 0) continue;
        final f = ((chestY - y01(v)) / (chestY - shirtHem)).clamp(0.0, 1.0);
        if (f <= 0) continue;
        final x = p[w * 3], z = p[w * 3 + 2] - cz;
        final r = math.sqrt(x * x + z * z);
        if (r < 1e-6) continue;
        final target = chestR[sectorOf(x, z + cz)] * 0.97 + 0.8 * cm;
        if (target <= r) continue;
        final nr = r + (target - r) * 0.8 * math.min(1.0, f * 2);
        p[w * 3] = x / r * nr;
        p[w * 3 + 2] = z / r * nr + cz;
      }
    }
    snapEdges(p);
    // 3) Kas çizgilerini sil: küçülmeyen (Taubin) yumuşatma. Açık kenarlar yalnızca kenar boyunca.
    for (var it = 0; it < 40; it++) {
      for (final lam in const [0.5, -0.53]) {
        final q = List<double>.from(p);
        for (var w = 0; w < n; w++) {
          final ns = edgeNb[w].isNotEmpty ? edgeNb[w] : nb[w];
          if (ns.isEmpty) continue;
          for (var c = 0; c < 3; c++) {
            var s = 0.0;
            for (final o in ns) {
              s += q[o * 3 + c];
            }
            p[w * 3 + c] = q[w * 3 + c] + lam * (s / ns.length - q[w * 3 + c]);
          }
        }
      }
    }
    // Kumaş kıvrımları: göğüsten eteğe inen yumuşak dikey dalgalar.
    if (drape) {
      for (var w = 0; w < n; w++) {
        final v = rep[w];
        if (kind[v] != 0) continue;
        final f = ((chestY + 0.04 - y01(v)) / (chestY + 0.04 - shirtHem)).clamp(0.0, 1.0);
        if (f <= 0) continue;
        final th = math.atan2(p[w * 3 + 2] - cz, p[w * 3]);
        final fold = 0.5 + 0.5 * math.sin(th * 11 + 1.4 * math.sin(th * 3 + 1));
        for (var c = 0; c < 3; c++) {
          p[w * 3 + c] += nn[w * 3 + c] * fold * 0.4 * cm * f;
        }
      }
    }
    snapEdges(p);
    // 4) Hiçbir yerde deriye değmesin: en az yarım şişirme payı kadar dışarıda kalsın.
    for (var w = 0; w < n; w++) {
      final minO = math.max(0.6, offset(rep[w]) * 0.6) * cm;
      var d = 0.0;
      for (var c = 0; c < 3; c++) {
        d += (p[w * 3 + c] - orig[w * 3 + c]) * nn[w * 3 + c];
      }
      if (d < minO) {
        for (var c = 0; c < 3; c++) {
          p[w * 3 + c] += nn[w * 3 + c] * (minO - d);
        }
      }
    }
    // 5) Yeni normaller (yumuşak yüzeyden).
    final fn = List<double>.filled(n * 3, 0);
    for (var t = 0; t < tris.length; t += 3) {
      final a = wl[weldOf[tris[t]]]!, b = wl[weldOf[tris[t + 1]]]!, c = wl[weldOf[tris[t + 2]]]!;
      final ux = p[b * 3] - p[a * 3], uy = p[b * 3 + 1] - p[a * 3 + 1], uz = p[b * 3 + 2] - p[a * 3 + 2];
      final vx = p[c * 3] - p[a * 3], vy = p[c * 3 + 1] - p[a * 3 + 1], vz = p[c * 3 + 2] - p[a * 3 + 2];
      final cx = uy * vz - uz * vy, cy = uz * vx - ux * vz, cz2 = ux * vy - uy * vx;
      for (final k in [a, b, c]) {
        fn[k * 3] += cx;
        fn[k * 3 + 1] += cy;
        fn[k * 3 + 2] += cz2;
      }
    }
    // Çıktı köşeleri: özgün köşe başına (dikişler korunur ama konum birleşik noktadan).
    final m = verts.length;
    final oPos = <double>[], oNrm = <double>[], oUv = <double>[], oJn = <int>[], oWt = <double>[];
    for (var i = 0; i < m; i++) {
      final v = verts[i], w = wl[weldOf[v]]!;
      var l = math.sqrt(fn[w * 3] * fn[w * 3] + fn[w * 3 + 1] * fn[w * 3 + 1] + fn[w * 3 + 2] * fn[w * 3 + 2]);
      if (l < 1e-12) l = 1;
      // Yönü özgün normalle aynı tarafa çevir (üçgen sırası tersse).
      final dot = fn[w * 3] * nn[w * 3] + fn[w * 3 + 1] * nn[w * 3 + 1] + fn[w * 3 + 2] * nn[w * 3 + 2];
      final sgn = dot < 0 ? -1 : 1;
      for (var c = 0; c < 3; c++) {
        oPos.add(p[w * 3 + c]);
        oNrm.add(sgn * fn[w * 3 + c] / l);
      }
      var (u, vv) = uvOf(v);
      if (panelUv) {
        // Gövdeyi saran düz doku: sırtta u = 0.5 + x/4W (0.25–0.75), önde u = 1 - x/4W; yanlarda
        // iki taraf buluşur. Numara sırtın ortasında, yüzey yumuşak olduğu için düz görünür.
        final x = p[w * 3].clamp(-panelHalfW * 1.0, panelHalfW * 1.0) / (4 * panelHalfW);
        final backSide = (p[w * 3 + 2] - cz) * front < 0;
        u = backSide ? 0.5 + x : 1 - x;
        vv = ((p[w * 3 + 1] - minY) / h - panelY0) / (panelY1 - panelY0); // kumaş yüzeyinin boyu
      }
      // Şerit dokuda uçlardan uzak dur: doku sarması karşı ucun rengini karıştırmasın.
      oUv.addAll(stripUv ? [u, 0.03 + 0.94 * vv] : [u, vv]);
      for (var c = 0; c < 4; c++) {
        oJn.add(skirtJoint(jn[v * 4 + c].round(), drape));
        oWt.add(wt[v * 4 + c]);
      }
    }
    final oIdx = [for (final t in tris) local[t]!];

    if (panelUv) {
      final dup = <int, int>{};
      for (var t = 0; t < oIdx.length; t += 3) {
        final us = [for (var e = 0; e < 3; e++) oUv[oIdx[t + e] * 2]];
        if (us.reduce(math.max) - us.reduce(math.min) < 0.5) continue;
        for (var e = 0; e < 3; e++) {
          final i = oIdx[t + e];
          if (oUv[i * 2] >= 0.5) continue;
          oIdx[t + e] = dup.putIfAbsent(i, () {
            final k = oPos.length ~/ 3;
            oPos.addAll(oPos.sublist(i * 3, i * 3 + 3));
            oNrm.addAll(oNrm.sublist(i * 3, i * 3 + 3));
            oUv.addAll([oUv[i * 2] + 1, oUv[i * 2 + 1]]);
            oJn.addAll(oJn.sublist(i * 4, i * 4 + 4));
            oWt.addAll(oWt.sublist(i * 4, i * 4 + 4));
            return k;
          });
        }
      }
    }
    final mainEnd = oPos.length ~/ 3, mainIdxEnd = oIdx.length;
    // Yaka: boyun çevresinde ayrı, düzgün bir şerit (boynun dibinden 1.3 cm yukarı).
    if (drape) {
      final seed = [
        for (var w = 0; w < n; w++) edgeNb[w].isNotEmpty && kind[rep[w]] == 0 && y01(rep[w]) > 0.78,
      ];
      var sx = 0.0, sz = 0.0, sn = 0;
      for (var w = 0; w < n; w++) {
        if (!seed[w]) continue;
        sx += p[w * 3];
        sz += p[w * 3 + 2];
        sn++;
      }
      final ncx = sx / sn, ncz = sz / sn;
      final band = <int, int>{}; // birleşik nokta -> şeridin alt köşesi (üstü +1)
      for (var w = 0; w < n; w++) {
        if (!seed[w]) continue;
        var hx = p[w * 3] - ncx, hz = p[w * 3 + 2] - ncz;
        final hl = math.sqrt(hx * hx + hz * hz);
        hx /= hl;
        hz /= hl;
        band[w] = oPos.length ~/ 3;
        for (final (up, inward) in const [(-0.3, 0.0), (1.3, 0.45)]) {
          oPos.addAll([p[w * 3] - hx * inward * cm, p[w * 3 + 1] + up * cm, p[w * 3 + 2] - hz * inward * cm]);
          oNrm.addAll([hx, 0, hz]);
          oUv.addAll([0.4375, 0.5]);
          final v = rep[w];
          for (var c = 0; c < 4; c++) {
            oJn.add(jn[v * 4 + c].round());
            oWt.add(wt[v * 4 + c]);
          }
        }
      }
      for (final a in band.keys) {
        for (final b in edgeNb[a]) {
          if (b <= a || !band.containsKey(b)) continue;
          final a0 = band[a]!, b0 = band[b]!;
          // Yüz dışa baksın.
          final ex = oPos[b0 * 3] - oPos[a0 * 3], ey = oPos[b0 * 3 + 1] - oPos[a0 * 3 + 1], ez = oPos[b0 * 3 + 2] - oPos[a0 * 3 + 2];
          final ux = oPos[(a0 + 1) * 3] - oPos[a0 * 3],
              uy = oPos[(a0 + 1) * 3 + 1] - oPos[a0 * 3 + 1],
              uz = oPos[(a0 + 1) * 3 + 2] - oPos[a0 * 3 + 2];
          final cx = ey * uz - ez * uy, cz3 = ex * uy - ey * ux;
          final out = cx * oNrm[a0 * 3] + cz3 * oNrm[a0 * 3 + 2] > 0;
          oIdx.addAll(out ? [a0, b0, b0 + 1, a0, b0 + 1, a0 + 1] : [a0, b0 + 1, b0, a0, a0 + 1, b0 + 1]);
        }
      }
    }
    final cnt = oPos.length ~/ 3;
    void emit(String g, int v0, int v1, List<int> ix) {
      final k = v1 - v0;
      layers.add({
        'group': g,
        'pos': Float32List.fromList(oPos.sublist(v0 * 3, v1 * 3)),
        'nrm': Float32List.fromList(oNrm.sublist(v0 * 3, v1 * 3)),
        'uv': Float32List.fromList(oUv.sublist(v0 * 2, v1 * 2)),
        'col': Float32List(k * 4)..fillRange(0, k * 4, 1),
        'jn': Uint16List.fromList(oJn.sublist(v0 * 4, v1 * 4)),
        'wt': Float32List.fromList(oWt.sublist(v0 * 4, v1 * 4)),
        'idx': Uint32List.fromList([for (final i in ix) i - v0]),
      });
    }

    emit(group, 0, mainEnd, oIdx.sublist(0, mainIdxEnd));
    if (cnt > mainEnd) emit('Kit', mainEnd, cnt, oIdx.sublist(mainIdxEnd));
    stdout.writeln('katman: $cnt köşe, ${oIdx.length ~/ 3} üçgen');
  }

  // Forma: gövde (yakadan eteğe) ve kısa kollar. Etek ve kol ağzı geniş.
  layer(
    take: (v) =>
        (kind[v] == 0 && y01(v) >= shirtHem) || (kind[v] == 1 && armT(v) <= sleeveEnd),
    offset: (v) {
      if (kind[v] == 1) return 1.0 + 1.0 * (armT(v) / sleeveEnd); // kol ağzına doğru bollaşır
      final y = y01(v);
      if (y > 0.79) return 0.5 + 0.7 * ((math.min(y, collarTop) - 0.79) / (collarTop - 0.79) - 1).abs(); // yaka boyna yakın
      return 1.2 + 0.4 * ((0.79 - y) / (0.79 - shirtHem)).clamp(0.0, 1.0);
    },
    drape: true,
    hemY01: shirtHem,
    // Kendi dokusu (lib/game/kit_texture.dart, shirtPanel): takım rengi ve sırt numarası.
    stripUv: false,
    panelUv: true,
    group: 'KitShirt',
    uvOf: (v) => (0, 0),
  );
  // Şort: belden paçaya, paçalar geniş.
  layer(
    take: (v) => kind[v] == 0 && y01(v) >= shortsHem && y01(v) <= shortsTop,
    // Formanın altında kalan bel kısmı dar (formadan dışarı taşmasın), etekten aşağısı paçaya doğru bollaşır.
    offset: (v) => y01(v) > shirtHem - 0.01 ? 0.6 : 0.9 + 1.9 * ((shirtHem - y01(v)) / (shirtHem - shortsHem)).clamp(0.0, 1.0),
    drape: false,
    hemY01: shortsHem,
    uvOf: (v) => (0.3125, ((y01(v) - shortsHem) / (shortsTop - shortsHem)).clamp(0.0, 1.0)),
  );

  // Krampon: ayağın üstüne ince, düzgün bir kabuk (parmak biçimi kaybolur), koyu taban.
  layer(
    take: (v) => kind[v] == 2 || (kind[v] == 0 && y01(v) < 0.075),
    offset: (v) => 0.35,
    drape: false,
    hemY01: 0.075,
    uvOf: (v) => (0.5625, (y01(v) / 0.075).clamp(0.0, 1.0)),
  );

  // glTF'ye ekle: yeni tampon görünümleri, erişimciler, malzeme, ağ ve düğüm.
  final extra = BytesBuilder();
  final base = bin.length + (4 - bin.length % 4) % 4;
  int addView(Uint8List data, {int? target}) {
    while (extra.length % 4 != 0) {
      extra.addByte(0);
    }
    views.add({
      'buffer': 0,
      'byteOffset': base + extra.length,
      'byteLength': data.length,
      'target': ?target,
    });
    extra.add(data);
    return views.length - 1;
  }

  int addAcc(Uint8List data, int ct, String type, int count, {List<double>? min, List<double>? max, int? target}) {
    accs.add({
      'bufferView': addView(data, target: target),
      'componentType': ct,
      'type': type,
      'count': count,
      'min': ?min,
      'max': ?max,
    });
    return accs.length - 1;
  }

  final materials = (j['materials'] as List).cast<Map<String, dynamic>>();
  materials.add({
    'name': 'MI_Kit',
    'pbrMetallicRoughness': {'baseColorFactor': [1, 1, 1, 1], 'metallicFactor': 0, 'roughnessFactor': 0.85},
  });
  final matIdx = materials.length - 1;
  final prims = <Map<String, dynamic>>[];
  for (final l in layers) {
    final p = l['pos'] as Float32List;
    final cnt = p.length ~/ 3;
    final mn = [1e9, 1e9, 1e9], mx = [-1e9, -1e9, -1e9];
    for (var i = 0; i < cnt; i++) {
      for (var c = 0; c < 3; c++) {
        mn[c] = math.min(mn[c], p[i * 3 + c]);
        mx[c] = math.max(mx[c], p[i * 3 + c]);
      }
    }
    Uint8List b(TypedData d) => d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    final idxList = l['idx'] as Uint32List;
    prims.add({
      'attributes': {
        'POSITION': addAcc(b(p), 5126, 'VEC3', cnt, min: mn, max: mx, target: 34962),
        'NORMAL': addAcc(b(l['nrm'] as Float32List), 5126, 'VEC3', cnt, target: 34962),
        'TEXCOORD_0': addAcc(b(l['uv'] as Float32List), 5126, 'VEC2', cnt, target: 34962),
        'COLOR_0': addAcc(b(l['col'] as Float32List), 5126, 'VEC4', cnt, target: 34962),
        'JOINTS_0': addAcc(b(l['jn'] as Uint16List), 5123, 'VEC4', cnt, target: 34962),
        'WEIGHTS_0': addAcc(b(l['wt'] as Float32List), 5126, 'VEC4', cnt, target: 34962),
      },
      'indices': addAcc(b(idxList), 5125, 'SCALAR', idxList.length, target: 34963),
      'material': matIdx,
    });
  }
  final meshes = (j['meshes'] as List).cast<Map<String, dynamic>>();
  // Düğümler: 'KitShirt' vücut dokusuyla boyanır, 'Kit' şerit dokuyla. Gövdeyle aynı ebeveyne.
  for (final g in ['KitShirt', 'Kit']) {
    meshes.add({
      'name': g,
      'primitives': [for (var i = 0; i < layers.length; i++) if (layers[i]['group'] == g) prims[i]],
    });
    nodes.add({'name': g, 'mesh': meshes.length - 1, 'skin': bodyNode['skin']});
    for (final n in nodes) {
      final ch = n['children'] as List?;
      if (ch != null && ch.contains(bodyNodeIdx)) ch.add(nodes.length - 1);
    }
  }

  final newBin = BytesBuilder()
    ..add(bin)
    ..add(Uint8List(base - bin.length))
    ..add(extra.toBytes());
  while (newBin.length % 4 != 0) {
    newBin.addByte(0);
  }
  final binBytes = newBin.toBytes();
  (j['buffers'] as List)[0] = {'byteLength': binBytes.length};
  var jsonBytes = utf8.encode(jsonEncode(j));
  jsonBytes = Uint8List.fromList([...jsonBytes, ...List.filled((4 - jsonBytes.length % 4) % 4, 0x20)]);
  final total = 12 + 8 + jsonBytes.length + 8 + binBytes.length;
  final o = BytesBuilder()
    ..add((ByteData(12)
          ..setUint32(0, 0x46546C67, Endian.little)
          ..setUint32(4, 2, Endian.little)
          ..setUint32(8, total, Endian.little))
        .buffer
        .asUint8List())
    ..add((ByteData(8)
          ..setUint32(0, jsonBytes.length, Endian.little)
          ..setUint32(4, 0x4E4F534A, Endian.little))
        .buffer
        .asUint8List())
    ..add(jsonBytes)
    ..add((ByteData(8)
          ..setUint32(0, binBytes.length, Endian.little)
          ..setUint32(4, 0x004E4942, Endian.little))
        .buffer
        .asUint8List())
    ..add(binBytes);
  out.writeAsBytesSync(o.toBytes());
  stdout.writeln('${out.path}: ${(total / 1024 / 1024).toStringAsFixed(2)} MB, boy ${h.toStringAsFixed(2)}');
}
