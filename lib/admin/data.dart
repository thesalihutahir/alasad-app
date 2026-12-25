import 'package:flutter/foundation.dart';

import '../config.dart';
import '../data/firestore_rest.dart';
import 'admin_push.dart';
import 'alerts.dart';
import 'api.dart';
import 'auth.dart';
import 'uploads.dart';

/// Same capability matrix as the website (lib/permissions.js). The app uses it
/// only to show or lock things; the server enforces it on every request.
const _superOnly = {
  'inbox.write',
  'directory.write',
  'finance.read',
  'finance.write',
  'settings.read',
  'settings.write',
  'admins.read',
  'admins.manage',
  'trash.purge',
  'storage.health',
  'newsletter.send',
};
const _primaryOnly = {'supers.manage', 'migrate'};

bool hasCap(AdminProfile? p, String cap) {
  if (p == null) return false;
  if (p.isPrimary) return true;
  if (p.status != 'active') return false;
  if (_primaryOnly.contains(cap)) return false;
  if (_superOnly.contains(cap)) return p.role == 'super_admin';
  return p.role == 'super_admin' || p.role == 'admin';
}

DateTime? asDate(Object? v) {
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  if (v is String) return DateTime.tryParse(v);
  if (v is Map && v['_seconds'] != null) return DateTime.fromMillisecondsSinceEpoch((v['_seconds'] as num).toInt() * 1000);
  return null;
}

/// Everything the admin screens share: the signed-in account, the server API,
/// uploads and cached lists read from Firestore under the admin's account.
class AdminData extends ChangeNotifier {
  AdminData(this.auth) : api = AdminApi(auth), uploads = Uploads(auth) {
    store = FirestoreRest(projectId: AppConfig.projectId, apiKey: AppConfig.apiKey, token: () => auth.idToken());
  }

  final AdminAuth auth;
  final AdminApi api;
  final Uploads uploads;
  late final FirestoreRest store;

  AdminProfile? profile;

  /// The bell on Home: what needs an admin and what other admins did.
  late final AdminAlerts alerts = AdminAlerts(this);
  final Map<String, List<Map<String, dynamic>>> _lists = {};
  final Map<String, Future<List<Map<String, dynamic>>>> _loading = {};
  Map<String, dynamic>? stats;

  /// Unread / pending counts (Inbox badge, Home "Needs attention").
  Map<String, int> counts = const {};
  int get inboxBadge => (counts['messages'] ?? 0) + (counts['volunteers'] ?? 0) + (counts['partners'] ?? 0);

  bool can(String cap) => hasCap(profile, cap);

  /// A Super Admin on a phone the website doesn't trust yet (two-step sign-in is on).
  bool secondStepNeeded = false;

  /// Confirms the account with the website and records the login.
  Future<void> startSession({bool fresh = false}) async {
    final r = await api.session(fresh ? 'login' : 'resume');
    profile = AdminProfile.fromJson((r['user'] as Map?)?.cast<String, dynamic>() ?? const {});
    secondStepNeeded = r['secondStep'] == 'needed';
    notifyListeners();
  }

  Future<void> signOut() async {
    await AdminPush.instance.unregister();
    try {
      await api.session('logout');
    } catch (_) {}
    await auth.signOut();
    profile = null;
    _lists.clear();
    stats = null;
    notifyListeners();
  }

  List<Map<String, dynamic>>? cached(String collection) => _lists[collection];

  /// Fills a list without the network (previews and tests).
  @visibleForTesting
  void seed(String collection, List<Map<String, dynamic>> rows) {
    _seeded = true;
    _lists[collection] = rows;
  }

  /// Lists a collection newest first. Items in the Trash are hidden, as on the website.
  Future<List<Map<String, dynamic>>> list(String collection, {String orderBy = 'createdAt', bool force = false, bool includeTrashed = false}) {
    if (!force && _lists.containsKey(collection)) return Future.value(_lists[collection]!);
    return _loading[collection] ??= () async {
      try {
        List<Map<String, dynamic>> rows;
        try {
          rows = await store.list(collection, orderBy: orderBy);
          // Firestore leaves out documents without the sort field: fetch unsorted if that hid everything.
          if (rows.isEmpty) rows = await store.list(collection);
        } on FirestoreException catch (e) {
          if (e.statusCode == 400) {
            rows = await store.list(collection);
          } else {
            rethrow;
          }
        }
        if (!includeTrashed) rows = rows.where((d) => d['trashed'] != true).toList();
        _lists[collection] = rows;
        Uploads.learnBucketFrom(rows.take(20));
        notifyListeners();
        return rows;
      } finally {
        _loading.remove(collection);
      }
    }();
  }

  Future<Map<String, dynamic>?> doc(String path) {
    // Design previews: read from seeded lists.
    final i = path.indexOf('/');
    final seeded = i > 0 ? _lists[path.substring(0, i)]?.where((d) => d['id'] == path.substring(i + 1)).firstOrNull : null;
    if (_seededOnly && seeded != null) return Future.value(Map<String, dynamic>.of(seeded));
    return store.get(path);
  }

  bool get _seededOnly => _lists.isNotEmpty && _seeded;
  bool _seeded = false;

  void invalidate(String collection) {
    _lists.remove(collection);
    notifyListeners();
  }

  Future<Map<String, dynamic>> loadStats() async {
    final r = await api.stats();
    stats = (r['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
    notifyListeners();
    return stats!;
  }

  /// Unread / pending counts for the Inbox badge and the Home "Needs attention" list.
  Future<Map<String, int>> attention() async {
    final out = <String, int>{};
    Future<void> count(String col, String key, bool Function(Map<String, dynamic>) test, {String orderBy = 'createdAt'}) async {
      try {
        out[key] = (await list(col, orderBy: orderBy, force: true)).where(test).length;
      } catch (_) {}
    }

    await Future.wait([
      count('contact_messages', 'messages', (d) => '${d['status'] ?? 'New'}' == 'New'),
      count('volunteers', 'volunteers', (d) => '${d['status'] ?? 'Pending'}' == 'Pending', orderBy: 'submittedAt'),
      count('partners', 'partners', (d) => '${d['status'] ?? 'New'}' == 'New', orderBy: 'submittedAt'),
      if (can('finance.read')) count('donations', 'donations', (d) => '${d['status'] ?? ''}' == 'Pending'),
    ]);
    counts = out;
    notifyListeners();
    return out;
  }
}
