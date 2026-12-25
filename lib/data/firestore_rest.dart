import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

class FirestoreException implements Exception {
  FirestoreException(this.statusCode, this.body);
  final int statusCode;
  final String body;
  @override
  String toString() => 'FirestoreException($statusCode)';
}

/// Minimal read-only Firestore client over the public REST API.
///
/// The app only reads public collections (the same ones the website reads
/// without signing in) and bumps the public play/download counters, so the
/// full Firebase SDK and a separate Firebase app registration are not needed.
class FirestoreRest {
  FirestoreRest({required this.projectId, required this.apiKey, http.Client? client, this.token}) : _client = client ?? http.Client();

  final String projectId;
  final String apiKey;
  final http.Client _client;

  /// Admin app only: returns the signed-in administrator's Firebase ID token,
  /// so reads run under that account and the security rules apply.
  final Future<String?> Function()? token;

  Future<Map<String, String>> _headers({bool json = false}) async {
    final t = token == null ? null : await token!();
    return {if (json) 'Content-Type': 'application/json', if (t != null && t.isNotEmpty) 'Authorization': 'Bearer $t'};
  }

  String get _root => 'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents';

  Future<List<Map<String, dynamic>>> list(String collection, {String? orderBy, bool descending = true}) async {
    final query = <String, dynamic>{
      'from': [
        {'collectionId': collection},
      ],
      if (orderBy != null)
        'orderBy': [
          {
            'field': {'fieldPath': orderBy},
            'direction': descending ? 'DESCENDING' : 'ASCENDING',
          },
        ],
    };
    final res = await _client.post(Uri.parse('$_root:runQuery?key=$apiKey'), headers: await _headers(json: true), body: jsonEncode({'structuredQuery': query})).timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) throw FirestoreException(res.statusCode, res.body);
    final rows = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
    return [
      for (final row in rows)
        if (row is Map && row['document'] is Map) decodeDocument(row['document'] as Map),
    ];
  }

  /// Reads one document, or null if it does not exist.
  Future<Map<String, dynamic>?> get(String path) async {
    final res = await _client.get(Uri.parse('$_root/$path?key=$apiKey'), headers: await _headers()).timeout(const Duration(seconds: 20));
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw FirestoreException(res.statusCode, res.body);
    return decodeDocument(jsonDecode(utf8.decode(res.bodyBytes)) as Map);
  }

  /// Lists a sub-collection, e.g. comments under audios/{id}.
  Future<List<Map<String, dynamic>>> listChildren(String parentPath, String collection, {String? orderBy, bool descending = true}) async {
    final query = <String, dynamic>{
      'from': [
        {'collectionId': collection},
      ],
      if (orderBy != null)
        'orderBy': [
          {
            'field': {'fieldPath': orderBy},
            'direction': descending ? 'DESCENDING' : 'ASCENDING',
          },
        ],
    };
    final res = await _client
        .post(Uri.parse('$_root/$parentPath:runQuery?key=$apiKey'), headers: await _headers(json: true), body: jsonEncode({'structuredQuery': query}))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw FirestoreException(res.statusCode, res.body);
    final rows = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
    return [
      for (final row in rows)
        if (row is Map && row['document'] is Map) decodeDocument(row['document'] as Map),
    ];
  }

  /// Posts a public comment the same way the website does
  /// (text, author, server time; the rules check each field).
  /// Saves a comment and returns its id.
  Future<String> addComment(String parentPath, {required String author, required String text}) async {
    final id = _randomId();
    final res = await _client
        .post(
          Uri.parse('$_root:commit?key=$apiKey'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'writes': [
              {
                'update': {
                  'name': 'projects/$projectId/databases/(default)/documents/$parentPath/comments/$id',
                  'fields': {
                    'text': {'stringValue': text},
                    'author': {'stringValue': author},
                    'createdAtClient': {'integerValue': '${DateTime.now().millisecondsSinceEpoch}'},
                  },
                },
                'updateTransforms': [
                  {'fieldPath': 'createdAt', 'setToServerValue': 'REQUEST_TIME'},
                ],
                'currentDocument': {'exists': false},
              },
            ],
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw FirestoreException(res.statusCode, res.body);
    return id;
  }

  static String _randomId() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random.secure();
    return List.generate(20, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// Adds 1 to a public counter (plays / downloads), exactly as the website does.
  /// Failures are ignored: counters must never block listening.
  Future<void> increment(String collection, String docId, String field) async {
    try {
      await _client
          .post(
            Uri.parse('$_root:commit?key=$apiKey'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'writes': [
                {
                  'transform': {
                    'document': 'projects/$projectId/databases/(default)/documents/$collection/$docId',
                    'fieldTransforms': [
                      {
                        'fieldPath': field,
                        'increment': {'integerValue': '1'},
                      },
                    ],
                  },
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 15));
    } catch (_) {}
  }
}

Map<String, dynamic> decodeDocument(Map<dynamic, dynamic> doc) {
  final name = doc['name'] as String? ?? '';
  final fields = (doc['fields'] as Map?) ?? const {};
  return {'id': name.split('/').last, for (final e in fields.entries) e.key as String: decodeValue(e.value as Map)};
}

dynamic decodeValue(Map<dynamic, dynamic> v) {
  if (v.containsKey('stringValue')) return v['stringValue'];
  if (v.containsKey('integerValue')) return int.tryParse('${v['integerValue']}') ?? 0;
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('booleanValue')) return v['booleanValue'] as bool;
  if (v.containsKey('timestampValue')) return DateTime.tryParse('${v['timestampValue']}');
  if (v.containsKey('nullValue')) return null;
  if (v.containsKey('referenceValue')) return v['referenceValue'];
  if (v.containsKey('mapValue')) {
    final f = ((v['mapValue'] as Map)['fields'] as Map?) ?? const {};
    return {for (final e in f.entries) e.key as String: decodeValue(e.value as Map)};
  }
  if (v.containsKey('arrayValue')) {
    final values = ((v['arrayValue'] as Map)['values'] as List?) ?? const [];
    return [for (final x in values) decodeValue(x as Map)];
  }
  return null;
}
