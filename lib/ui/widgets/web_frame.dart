// A web page shown inside the app: a WebView on Android, an <iframe> in the
// iPhone (web) build. Used for Facebook's live player and the spam check.
export 'web_frame_io.dart' if (dart.library.js_interop) 'web_frame_web.dart';
