// Hazır web derlemesini yerelde sunar (yalnızca geliştirme için).
// Kullanım: dart run tools/serve.dart <klasör> <port>
import 'dart:io';

Future<void> main(List<String> args) async {
  final root = Directory(args.isNotEmpty ? args[0] : 'build/web');
  final port = args.length > 1 ? int.parse(args[1]) : 8792;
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
