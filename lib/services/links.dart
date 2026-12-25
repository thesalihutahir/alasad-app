import 'package:flutter/services.dart';

import 'push.dart';

/// Website links shared on WhatsApp etc. that Android hands to the app
/// (App Links). They open the same screen as the website path.
class Links {
  static const _channel = MethodChannel('alasad/links');

  static Future<void> init() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open' && call.arguments is String) Push.instance.openPath(call.arguments as String);
    });
    try {
      final first = await _channel.invokeMethod<String>('initial');
      if (first != null && first.isNotEmpty) Push.instance.openPath(first);
    } catch (_) {
      // Not on Android, or no link: nothing to open.
    }
  }
}
