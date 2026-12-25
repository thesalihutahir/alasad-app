import 'dart:js_interop';

import 'package:web/web.dart' as web;

class WebOffline {
  static const _cache = 'aef-offline';

  /// Address the service worker answers for a saved file (inside /app/).
  static String urlFor(String key) => Uri.parse(web.document.baseURI).resolve('offline/${Uri.encodeComponent(key)}').toString();

  /// Downloads [url] and keeps it. Returns the size in bytes. Throws on failure.
  static Future<int> save(String key, String url, String type, void Function(double) progress) async {
    final res = await web.window.fetch(url.toJS).toDart;
    if (!res.ok) throw Exception('HTTP ${res.status}');
    final total = int.tryParse(res.headers.get('content-length') ?? '') ?? 0;
    final reader = res.body!.getReader() as web.ReadableStreamDefaultReader;
    final parts = <JSAny>[];
    var got = 0;
    while (true) {
      final chunk = await reader.read().toDart;
      if (chunk.done) break;
      final bytes = chunk.value as JSUint8Array;
      parts.add(bytes);
      got += bytes.toDart.lengthInBytes;
      if (total > 0) progress(got / total);
    }
    final ct = res.headers.get('content-type');
    final blob = web.Blob(parts.toJS, web.BlobPropertyBag(type: ct != null && ct.isNotEmpty ? ct : type));
    final cache = await web.window.caches.open(_cache).toDart;
    final headers = web.Headers()
      ..set('Content-Type', blob.type)
      ..set('Content-Length', '${blob.size}');
    await cache.put(urlFor(key).toJS, web.Response(blob, web.ResponseInit(status: 200, headers: headers))).toDart;
    return blob.size;
  }

  static Future<void> delete(String key) async {
    final cache = await web.window.caches.open(_cache).toDart;
    await cache.delete(urlFor(key).toJS).toDart;
  }

  static Future<bool> has(String key) async {
    final cache = await web.window.caches.open(_cache).toDart;
    return (await cache.match(urlFor(key).toJS).toDart) != null;
  }

  /// Asks the browser not to clear saved files when space runs low.
  static Future<void> persist() async {
    try {
      await web.window.navigator.storage.persist().toDart;
    } catch (_) {}
  }
}
