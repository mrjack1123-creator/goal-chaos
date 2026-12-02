// Hazır web derlemesini yerelde sunar (yalnızca geliştirme için).
// Kullanım: dart tools/serve.dart <klasör> <port>
//
// Ek olarak ekran turu için:
//   POST /kaydet?ad=<ad>&boy=<GxY>  gövdesi PNG: ekran_turu/<boy>/<ad>.png olarak kaydeder
//   GET  /tur?boy=<GxY>             o boydaki görüntüleri küçük resim sayfası olarak gösterir
//   GET  /tur-dosya/<boy>/<ad>.png  tek görüntü
import 'dart:io';

Future<void> main(List<String> args) async {
  final root = Directory(args.isNotEmpty ? args[0] : 'build/web');
  final port = args.length > 1 ? int.parse(args[1]) : 8792;
  final tourRoot = Directory('ekran_turu');
  const types = {
    'html': 'text/html; charset=utf-8',
    'js': 'application/javascript',
    'mjs': 'application/javascript',
    'json': 'application/json',
    'wasm': 'application/wasm',
    'png': 'image/png',
    'css': 'text/css',
    'otf': 'font/otf',
    'ttf': 'font/ttf',
    'wav': 'audio/wav',
    'bin': 'application/octet-stream',
  };
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('Sunuluyor: http://localhost:$port (${root.path})');
  await for (final req in server) {
    var path = Uri.decodeComponent(req.uri.path);

    // --- ekran turu: görüntü kaydet
    if (path == '/kaydet' && req.method == 'POST') {
      final ad = (req.uri.queryParameters['ad'] ?? 'adsiz').replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
      final boy = (req.uri.queryParameters['boy'] ?? '390x844').replaceAll(RegExp(r'[^0-9x]'), '');
      final bytes = <int>[];
      await for (final c in req) {
        bytes.addAll(c);
      }
      final dir = Directory('${tourRoot.path}/$boy')..createSync(recursive: true);
      if (bytes.isNotEmpty) File('${dir.path}/$ad.png').writeAsBytesSync(bytes);
      if (ad == '_bitti') File('${dir.path}/_bitti').writeAsStringSync(DateTime.now().toIso8601String());
      req.response.statusCode = 200;
      await req.response.close();
      continue;
    }
    // --- ekran turu: küçük resim sayfası
    if (path == '/tur') {
      final boy = (req.uri.queryParameters['boy'] ?? '390x844').replaceAll(RegExp(r'[^0-9x]'), '');
      final cols = int.tryParse(req.uri.queryParameters['sutun'] ?? '') ?? 8;
      final onek = req.uri.queryParameters['onek'] ?? '';
      final ara = req.uri.queryParameters['ara'] ?? '';
      final dir = Directory('${tourRoot.path}/$boy');
      final files = dir.existsSync()
          ? (dir.listSync().whereType<File>().where((f) => f.path.endsWith('.png')).toList()..sort((a, b) => a.path.compareTo(b.path)))
          : <File>[];
      final b = StringBuffer('<!doctype html><meta charset=utf-8><body style="margin:0;background:#111;color:#ddd;font:11px monospace">'
          '<div style="display:grid;grid-template-columns:repeat($cols,1fr);gap:4px;padding:4px">');
      for (final f in files) {
        final ad = f.uri.pathSegments.last.replaceAll('.png', '');
        if (onek.isNotEmpty && !ad.startsWith(onek)) continue;
        if (ara.isNotEmpty && !ad.contains(ara)) continue;
        b.write('<figure style="margin:0"><img src="/tur-dosya/$boy/$ad.png" style="width:100%;display:block"><figcaption>$ad</figcaption></figure>');
      }
      b.write('</div>');
      req.response.headers.contentType = ContentType.parse(types['html']!);
      req.response.write(b.toString());
      await req.response.close();
      continue;
    }
    if (path.startsWith('/tur-dosya/')) {
      final rel = path.substring('/tur-dosya/'.length).replaceAll('..', '');
      final f = File('${tourRoot.path}/$rel');
      if (!f.existsSync()) {
        req.response.statusCode = 404;
        await req.response.close();
        continue;
      }
      req.response.headers.contentType = ContentType.parse('image/png');
      req.response.headers.set('Cache-Control', 'no-store');
      await req.response.addStream(f.openRead());
      await req.response.close();
      continue;
    }

    // Eski derlemeyi önbellekte tutan servis çalışanını kapat: tarayıcı her zaman son derlemeyi alsın.
    if (path == '/flutter_service_worker.js') {
      req.response.headers.contentType = ContentType.parse('application/javascript');
      req.response.headers.set('Cache-Control', 'no-store');
      req.response.write("self.addEventListener('install',()=>self.skipWaiting());"
          "self.addEventListener('activate',e=>e.waitUntil(caches.keys()"
          ".then(k=>Promise.all(k.map(c=>caches.delete(c))))"
          ".then(()=>self.registration.unregister())"
          ".then(()=>self.clients.matchAll()).then(cs=>cs.forEach(c=>c.navigate(c.url)))));");
      await req.response.close();
      continue;
    }
    if (path.endsWith('/')) path += 'index.html';
    final file = File('${root.path}$path');
    if (!file.path.startsWith(root.path) || !await file.exists()) {
      req.response.statusCode = 404;
      await req.response.close();
      continue;
    }
    final ext = path.split('.').last;
    req.response.headers.contentType = ContentType.parse(types[ext] ?? 'application/octet-stream');
    req.response.headers.set('Cache-Control', 'no-store'); // her derlemede taze dosya
    await req.response.addStream(file.openRead());
    await req.response.close();
  }
}
