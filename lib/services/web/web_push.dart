// Notifications for the iPhone (web) app: standard Web Push with the
// website's public VAPID key. The Android app uses Firebase instead.
export 'web_push_stub.dart' if (dart.library.js_interop) 'web_push_web.dart';
