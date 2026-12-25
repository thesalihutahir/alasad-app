import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'firestore_rest.dart';
import 'models.dart';

typedef Doc = Map<String, dynamic>;

extension DocX on Doc {
  String get id => '${this['id'] ?? ''}';
  String s(String key) => this[key] == null ? '' : '${this[key]}'.trim();
  String? opt(String key) {
    final v = s(key);
    return v.isEmpty ? null : v;
  }

  DateTime? d(String key) => parseDate(this[key]);
  int n(String key) => (this[key] is num) ? (this[key] as num).toInt() : int.tryParse(s(key)) ?? 0;
}

/// Every public collection the app shows, cached on the phone so the whole app
/// opens offline. Lists come from memory, then disk, then the network.
class ContentStore extends ChangeNotifier {
  ContentStore(this.api);

  final FirestoreRest api;
  final Map<String, List<Doc>> _lists = {};
  final Map<String, Doc?> _docs = {};
  final Map<String, Future<void>> _inflight = {};
  bool offline = false;
  late final Directory _dir;
  SharedPreferences? _web; // the web build keeps its copy in browser storage
  bool _ready = false;

  static const _orderBy = {
    'audios': 'date',
    'audio_series': 'createdAt',
    'podcasts': 'date',
    'podcast_shows': 'createdAt',
    'videos': 'date',
    'video_playlists': 'createdAt',
    'ebooks': 'createdAt',
    'ebook_collections': 'createdAt',
    'gallery_albums': 'createdAt',
    'gallery_photos': 'createdAt',
    'articles': 'createdAt',
    'news': 'createdAt',
    'research': 'createdAt',
    'programs': 'createdAt',
    'events': 'date',
    'leadership_members': 'order',
    'team_members': 'createdAt',
    'donation_funds': 'createdAt',
  };

  Future<void> init() async {
    if (kIsWeb) {
      _web = await SharedPreferences.getInstance();
      _ready = true;
      return;
    }
    _dir = Directory('${(await getApplicationSupportDirectory()).path}/content');
    await _dir.create(recursive: true);
    _ready = true;
  }

  File _file(String key) => File('${_dir.path}/${key.replaceAll('/', '__')}.json');

  /// Synchronous view of a collection (empty until loaded). Call [load] to fill it.
  List<Doc> list(String collection) => _lists[collection] ?? const [];
  bool has(String collection) => _lists.containsKey(collection);
  Doc? doc(String path) => _docs[path];

  /// Loads a collection: cached copy first (instant), then a network refresh.
  Future<void> load(String collection, {bool force = false}) {
    if (!force && _inflight[collection] != null) return _inflight[collection]!;
    final f = _load(collection, force);
    _inflight[collection] = f;
    return f.whenComplete(() => _inflight.remove(collection));
  }

  Future<void> _load(String collection, bool force) async {
    if (!_ready) return;
    if (!_lists.containsKey(collection)) {
      final cached = await _readCache(collection);
      if (cached is List) {
        _lists[collection] = [for (final x in cached) _revive(Map<String, dynamic>.from(x as Map))..['_col'] = collection];
        notifyListeners();
      }
    }
    if (!AppConfig.isConfigured) return;
    try {
      final now = DateTime.now();
      final raw = await api.list(collection, orderBy: _orderBy[collection]);
      final live = raw.where((m) => isLive(m, now)).toList();
      _lists[collection] = [for (final m in live) m..['_col'] = collection];
      offline = false;
      await _writeCache(collection, live);
    } catch (_) {
      offline = true;
      _lists.putIfAbsent(collection, () => const []);
    }
    notifyListeners();
  }

  Future<void> loadAll(Iterable<String> collections, {bool force = false}) => Future.wait([for (final c in collections) load(c, force: force)]);

  /// Loads a single document such as general_settings/homepage.
  Future<Doc?> loadDoc(String path) async {
    if (!_ready) return _docs[path];
    if (!_docs.containsKey(path)) {
      final cached = await _readCache(path);
      if (cached is Map) _docs[path] = _revive(Map<String, dynamic>.from(cached));
    }
    if (AppConfig.isConfigured) {
      try {
        final d = await api.get(path);
        _docs[path] = d;
        await _writeCache(path, d);
      } catch (_) {}
    }
    notifyListeners();
    return _docs[path];
  }

  /// Fills the store without network or disk, for tests and previews.
  @visibleForTesting
  void seed(Map<String, List<Doc>> lists, [Map<String, Doc> docs = const {}]) {
    lists.forEach((k, v) => _lists[k] = [for (final m in v) m..['_col'] = k]);
    _docs.addAll(docs);
    notifyListeners();
  }

  Doc? find(String collection, String id) {
    for (final d in list(collection)) {
      if (d.id == id) return d;
    }
    return null;
  }

  Future<dynamic> _readCache(String key) async {
    try {
      if (_web != null) {
        final v = _web!.getString('content:$key');
        return v == null ? null : jsonDecode(v);
      }
      final f = _file(key);
      if (await f.exists()) return jsonDecode(await f.readAsString());
    } catch (_) {}
    return null;
  }

  Future<void> _writeCache(String key, Object? value) async {
    try {
      final json = jsonEncode(value, toEncodable: (o) => o is DateTime ? {r'$date': o.toIso8601String()} : '$o');
      if (_web != null) {
        await _web!.setString('content:$key', json);
        return;
      }
      await _file(key).writeAsString(json);
    } catch (_) {}
  }

  static dynamic _reviveValue(dynamic v) {
    if (v is Map) {
      if (v.length == 1 && v.containsKey(r'$date')) return DateTime.tryParse('${v[r'$date']}');
      return {for (final e in v.entries) '${e.key}': _reviveValue(e.value)};
    }
    if (v is List) return [for (final x in v) _reviveValue(x)];
    return v;
  }

  static Doc _revive(Map<String, dynamic> m) => Map<String, dynamic>.from(_reviveValue(m) as Map);
}
