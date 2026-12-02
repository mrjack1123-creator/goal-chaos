// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:typed_data';

/// Geliştirme sunucusuna (tools/serve.dart) PNG gönderir; ekran_turu klasörüne kaydedilir.
Future<void> postPng(String name, String size, List<int> bytes) async {
  await html.HttpRequest.request(
    '/kaydet?ad=${Uri.encodeQueryComponent(name)}&boy=${Uri.encodeQueryComponent(size)}',
    method: 'POST',
    sendData: Uint8List.fromList(bytes),
  );
}
