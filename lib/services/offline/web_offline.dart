// Offline saving in the iPhone (web) build: files go into the browser's
// Cache storage and the app's service worker (web/sw.js) serves them at
// /app/offline/<key>, with seeking (Range) support. Android uses real files.
export 'web_offline_stub.dart' if (dart.library.js_interop) 'web_offline_web.dart';
