import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../ui/widgets/human_check.dart';

/// Sends public forms through the website's /api/forms endpoint, so the app
/// gets the same validation, spam protection and confirmation emails.
///
/// When the website's spam check (Cloudflare Turnstile) is switched on, it answers
/// "verification_failed"; the app then shows the same check in a small sheet and
/// sends the form again with its token. While the check is off, nothing extra shows.
class Forms {
  static Future<({bool ok, String? message})> submit(String form, Map<String, String> fields, {BuildContext? context}) async {
    var r = await _send(form, fields, null);
    if (r.code == 'verification_failed' && context != null && context.mounted) {
      final token = await HumanCheck.token(context);
      if (token == null) return (ok: false, message: _message('verification_failed'));
      r = await _send(form, fields, token);
    }
    return (ok: r.ok, message: r.ok ? null : r.message);
  }

  static Future<({bool ok, String? code, String? message})> _send(String form, Map<String, String> fields, String? token) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.siteUrl}/api/forms'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'form': form, 'fields': fields, 'turnstileToken': ?token}),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode == 200) return (ok: true, code: null, message: null);
      final body = jsonDecode(res.body);
      final code = body is Map ? '${body['error']}' : null;
      return (ok: false, code: code, message: _message(code));
    } catch (_) {
      return (ok: false, code: 'offline', message: 'You appear to be offline. Please try again when you are connected.');
    }
  }

  static String _message(String? code) => switch (code) {
    'too_many' => 'You have sent several submissions in a short time. Please wait a few minutes and try again.',
    'invalid' || 'bad_request' => 'Please check the details and try again.',
    'verification_failed' => 'We could not check that you are human. Please try again.',
    _ => 'Something went wrong. Please try again.',
  };
}
