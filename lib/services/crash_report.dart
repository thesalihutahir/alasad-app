import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../config.dart';

/// Sends app errors to the website (/api/app-error) so the team can see when
/// something breaks on someone's phone. No personal data: only the app version,
/// Android version, the error and where in the code it happened.
/// At most 5 reports per app session, and the same error only once.
class CrashReport {
  static final Set<String> _sent = {};
  static String _version = '';
  static bool _on = false;

  static String _app = 'public';

  /// [app] is 'public' or 'admin'.
  static Future<void> init({String app = 'public'}) async {
    _app = app;
    if (kDebugMode) return;
    try {
      final info = await PackageInfo.fromPlatform();
      _version = '${info.version}+${info.buildNumber}';
    } catch (_) {}
    _on = true;
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      report(details.exception, details.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      report(error, stack);
      return true;
    };
  }

  static void report(Object error, StackTrace? stack) {
    if (!_on || _sent.length >= 5) return;
    final message = '$error';
    final where = (stack?.toString() ?? '').split('\n').take(25).join('\n');
    final key = '$message|${where.split('\n').take(3).join()}';
    if (!_sent.add(key)) return;
    unawaited(
      http
          .post(
            Uri.parse('${AppConfig.siteUrl}/api/app-error'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'app': _app,
              'version': _version,
              'android': kIsWeb ? 'web' : Platform.operatingSystemVersion,
              'message': message.length > 500 ? message.substring(0, 500) : message,
              'stack': where.length > 4000 ? where.substring(0, 4000) : where,
            }),
          )
          .timeout(const Duration(seconds: 15))
          .then((_) {}, onError: (_) {}),
    );
  }
}
