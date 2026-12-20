import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Sends public forms through the website's /api/forms endpoint, so the app
/// gets the same validation, spam protection and confirmation emails.
class Forms {
  static Future<({bool ok, String? message})> submit(String form, Map<String, String> fields) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.siteUrl}/api/forms'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'form': form, 'fields': fields}),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode == 200) return (ok: true, message: null);
      final body = jsonDecode(res.body);
      return (ok: false, message: _message(body is Map ? '${body['error']}' : null));
    } catch (_) {
      return (ok: false, message: 'You appear to be offline. Please try again when you are connected.');
    }
  }

  static String _message(String? code) => switch (code) {
        'too_many' => 'You have sent several submissions in a short time. Please wait a few minutes and try again.',
        'invalid' || 'bad_request' => 'Please check the details and try again.',
        _ => 'Something went wrong. Please try again.',
      };
}
