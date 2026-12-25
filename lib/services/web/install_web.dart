import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// True in a phone's browser tab (not opened from the home screen).
bool get shouldOfferInstall {
  final standalone = web.window.matchMedia('(display-mode: standalone)').matches ||
      (web.window.navigator as JSObject).getProperty<JSAny?>('standalone'.toJS)?.dartify() == true;
  if (standalone) return false;
  final ua = web.window.navigator.userAgent.toLowerCase();
  return ua.contains('iphone') || ua.contains('ipad') || ua.contains('android') || (ua.contains('macintosh') && web.window.navigator.maxTouchPoints > 1);
}
