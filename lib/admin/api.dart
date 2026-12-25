import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import 'auth.dart';

class AdminApiException implements Exception {
  AdminApiException(this.message, {this.code = '', this.status = 0});
  final String message;
  final String code;
  final int status;
  @override
  String toString() => message;
}

/// Marks a value the server replaces with its own time (Firestore serverTimestamp).
const serverTime = {'__sv': 'ts'};

/// Encodes a date the way the website's admin pages send it.
Map<String, int> ts(DateTime d) => {'__ts': d.millisecondsSinceEpoch};

/// Client for the website's admin server API. Every change the app makes goes
/// through it, so the server checks permissions, validates, keeps version
/// history and writes the Activity log, exactly as for the website's Admin.
class AdminApi {
  AdminApi(this.auth, {http.Client? client}) : _client = client ?? http.Client();

  final AdminAuth auth;
  final http.Client _client;

  /// Set by the UI: asks the administrator for their password and returns
  /// true once they have signed in again (needed for sensitive actions).
  Future<bool> Function()? onReauth;

  /// Set by the UI: asks for the emailed code (Super Admins' two-step sign-in on a new
  /// device) and returns true once this phone is trusted.
  Future<bool> Function()? onSecondStep;

  Future<Map<String, dynamic>> get(String path) => _request('GET', path);
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) => _request('POST', path, body: body);
  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) => _request('PUT', path, body: body);

  Future<Map<String, dynamic>> _request(String method, String path, {Map<String, dynamic>? body, bool retried = false}) async {
    final token = await auth.idToken();
    if (token == null) throw AdminApiException('Please sign in again.', code: 'no_user', status: 401);
    final uri = Uri.parse('${AppConfig.siteUrl}$path');
    final device = await auth.deviceToken();
    final headers = {'Authorization': 'Bearer $token', if (body != null) 'Content-Type': 'application/json', if (device.isNotEmpty) 'X-Admin-Device': device};
    http.Response res;
    try {
      res = method == 'GET'
          ? await _client.get(uri, headers: headers).timeout(const Duration(seconds: 60))
          : method == 'PUT'
          ? await _client.put(uri, headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 60))
          : await _client.post(uri, headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 60));
    } catch (_) {
      throw AdminApiException('No connection. Please check your internet and try again.', code: 'offline');
    }
    Map<String, dynamic> json = const {};
    try {
      final v = jsonDecode(utf8.decode(res.bodyBytes));
      if (v is Map<String, dynamic>) json = v;
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300 && json['ok'] != false) return json;

    final code = '${json['code'] ?? ''}';
    if (res.statusCode == 403 && (code == 'second_step' || json['error'] == 'second_step') && !retried && !path.contains('/second-step/')) {
      // A Super Admin on a phone the website does not know yet: confirm with the emailed code.
      if (onSecondStep != null && await onSecondStep!()) return _request(method, path, body: body, retried: true);
      throw AdminApiException('Confirm this phone with the code we email you, then try again.', code: 'second_step', status: 403);
    }
    if (code == 'recent_auth' && !retried && onReauth != null) {
      if (await onReauth!()) return _request(method, path, body: body, retried: true);
      throw AdminApiException('Password confirmation was cancelled.', code: code, status: res.statusCode);
    }
    if (code == 'bad_token' && !retried) {
      await auth.idToken(force: true);
      return _request(method, path, body: body, retried: true);
    }
    final msg = json['error'] as String?;
    throw AdminApiException(msg ?? (res.statusCode == 404 ? 'This feature is not on the website yet.' : 'Request failed (${res.statusCode}). Please try again.'), code: code, status: res.statusCode);
  }

  // ---- friendly wrappers (same as the website's lib/adminApi.js) -------------

  Future<Map<String, dynamic>> session(String event) => post('/api/admin/session', {'event': event});

  /// ops: [{op: create|update|set|delete, path, data, merge}]
  Future<Map<String, dynamic>> write(List<Map<String, dynamic>> ops) => post('/api/admin/write', {'ops': ops});

  Future<String> create(String collection, Map<String, dynamic> data) async {
    final r = await write([
      {'op': 'create', 'path': collection, 'data': data},
    ]);
    final results = r['results'] as List?;
    return results != null && results.isNotEmpty ? '${(results.first as Map)['id'] ?? ''}' : '';
  }

  Future<void> update(String path, Map<String, dynamic> data) => write([
    {'op': 'update', 'path': path, 'data': data},
  ]);

  Future<void> set(String path, Map<String, dynamic> data, {bool merge = false}) => write([
    {'op': 'set', 'path': path, 'data': data, 'merge': merge},
  ]);

  /// Content goes to the Trash (restorable for 30 days); other records are removed.
  Future<void> delete(String path) => write([
    {'op': 'delete', 'path': path},
  ]);

  Future<Map<String, dynamic>> stats() => get('/api/admin/stats');
  Future<Map<String, dynamic>> audit({String cursor = '', String q = '', String category = ''}) {
    final p = {'cursor': cursor, 'q': q, 'category': category}..removeWhere((_, v) => v.isEmpty);
    final qs = p.isEmpty ? '' : '?${Uri(queryParameters: p).query}';
    return get('/api/admin/audit$qs');
  }
}
