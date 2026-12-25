import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import '../../config.dart';

class WebPush {
  /// iPhone needs iOS 16.4+ and the app opened from the home screen.
  static bool get supported => web.window.has('PushManager') && web.window.has('Notification') && web.window.navigator.has('serviceWorker');

  static Future<web.PushSubscription?> _current() async {
    final reg = await web.window.navigator.serviceWorker.ready.toDart;
    return reg.pushManager.getSubscription().toDart;
  }

  static Future<bool> isOn() async {
    if (!supported) return false;
    try {
      return web.Notification.permission == 'granted' && await _current() != null;
    } catch (_) {
      return false;
    }
  }

  /// Must be called from a tap (Safari asks only then). Returns ok, denied, unsupported or error.
  static Future<String> turnOn(String vapidKey, List<String> topics) async {
    if (!supported || vapidKey.isEmpty) return 'unsupported';
    try {
      final permission = (await web.Notification.requestPermission().toDart).toDart;
      if (permission != 'granted') return 'denied';
      final reg = await web.window.navigator.serviceWorker.ready.toDart;
      var sub = await reg.pushManager.getSubscription().toDart;
      sub ??= await reg.pushManager.subscribe(web.PushSubscriptionOptionsInit(userVisibleOnly: true, applicationServerKey: _key(vapidKey).toJS)).toDart;
      return await _send(sub, topics) ? 'ok' : 'error';
    } catch (_) {
      return 'error';
    }
  }

  static Future<void> updateTopics(List<String> topics) async {
    final sub = await _current();
    if (sub != null) await _send(sub, topics);
  }

  static Future<bool> _send(web.PushSubscription sub, List<String> topics) async {
    final json = (sub.toJSON() as JSAny).dartify();
    final res = await http.post(Uri.parse('${AppConfig.siteUrl}/api/app/web-push'),
        headers: const {'Content-Type': 'application/json'}, body: jsonEncode({'subscription': json, 'topics': topics}));
    return res.statusCode >= 200 && res.statusCode < 300;
  }

  /// A notification tapped while the app is open (sent by sw.js).
  static void listen(void Function(Map<String, String> data) onOpen) {
    if (!web.window.navigator.has('serviceWorker')) return;
    web.window.navigator.serviceWorker.addEventListener(
        'message',
        ((web.MessageEvent e) {
          final d = e.data.dartify();
          if (d is Map && d['aefPush'] is Map) {
            onOpen({for (final x in (d['aefPush'] as Map).entries) '${x.key}': '${x.value ?? ''}'});
          }
        }).toJS);
  }

  /// The screen to open when the app was started by tapping a notification (?open=/path).
  static String? launchPath() {
    final p = Uri.parse(web.window.location.href).queryParameters['open'];
    return p == null || p.isEmpty ? null : p;
  }

  static Uint8List _key(String base64Url) {
    var s = base64Url.replaceAll('-', '+').replaceAll('_', '/');
    while (s.length % 4 != 0) {
      s += '=';
    }
    return base64Decode(s);
  }
}
