import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

/// One entry in the admin notifications list (the bell on Home).
class AdminAlert {
  const AdminAlert({required this.kind, required this.title, required this.subtitle, required this.at, required this.item, this.collection = ''});

  /// message | volunteer | partner | donation | activity
  final String kind;
  final String title;
  final String subtitle;
  final DateTime at;
  final Map<String, dynamic> item;

  /// The Firestore collection the item lives in (inbox kinds and donations).
  final String collection;
}

/// The admin's notifications: things waiting for an admin (new messages,
/// applications, donations to confirm) and what other admins did recently.
/// Built from data the admin can already read; "seen" is kept on this phone.
class AdminAlerts extends ChangeNotifier {
  AdminAlerts(this.data);
  final AdminData data;

  List<AdminAlert>? items;
  DateTime? seenAt;
  bool loading = false;

  String get _key => 'admin_alerts_seen_${data.profile?.uid ?? ''}';

  int get unseen => items == null ? 0 : items!.where((a) => seenAt == null || a.at.isAfter(seenAt!)).length;

  bool isNew(AdminAlert a) => seenAt == null || a.at.isAfter(seenAt!);

  Future<void> load() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      try {
        final ms = (await SharedPreferences.getInstance()).getInt(_key);
        seenAt = ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
      } catch (_) {}
      final out = <AdminAlert>[];
      final me = data.profile?.uid;

      // Same sources and rules as the website admin's notifications: newest 20 of
      // each kind from the last 30 days, 15 activity entries by other admins, 40 at most.
      final since = DateTime.now().subtract(const Duration(days: 30));
      final isSuper = data.can('finance.read');

      Future<void> inbox(String col, String kind, Set<String> statuses, String orderBy, String Function(Map<String, dynamic>) title, String Function(Map<String, dynamic>) sub) async {
        try {
          final rows = <AdminAlert>[];
          for (final d in await data.list(col, orderBy: orderBy, force: true)) {
            if (!statuses.contains('${d['status'] ?? ''}')) continue;
            final at = asDate(d[orderBy] ?? d['createdAt']);
            if (at == null || at.isBefore(since)) continue;
            rows.add(AdminAlert(kind: kind, title: title(d), subtitle: sub(d), at: at, item: d, collection: col));
          }
          rows.sort((a, b) => b.at.compareTo(a.at));
          out.addAll(rows.take(20));
        } catch (_) {}
      }

      Future<void> activity() async {
        try {
          final r = await data.api.audit();
          var n = 0;
          for (final e in (r['entries'] as List? ?? const [])) {
            final m = (e as Map).cast<String, dynamic>();
            if (m['actorUid'] == me) continue;
            final at = asDate(m['createdAt']);
            if (at == null || at.isBefore(since)) continue;
            out.add(AdminAlert(kind: 'activity', title: '${m['summary'] ?? m['action'] ?? ''}', subtitle: '${m['actorName'] ?? 'System'}', at: at, item: m));
            if (++n >= 15) break;
          }
        } catch (_) {}
      }

      String naira(Object? v) {
        final n = num.tryParse('$v') ?? 0;
        final s = n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
        return '₦$s';
      }

      await Future.wait([
        inbox(
          'contact_messages',
          'message',
          {'New'},
          'createdAt',
          (d) => 'New message from ${d['fullName'] ?? d['name'] ?? d['email'] ?? 'someone'}',
          (d) => '${d['subject'] ?? ''}'.isNotEmpty ? '${d['subject']}' : '${d['message'] ?? ''}',
        ),
        inbox('partners', 'partner', {'New'}, 'submittedAt', (d) => 'Partnership inquiry: ${d['organization'] ?? 'new'}', (d) => '${d['contactPerson'] ?? ''}'),
        if (isSuper) inbox('volunteers', 'volunteer', {'Pending'}, 'submittedAt', (d) => 'Volunteer application: ${d['fullName'] ?? 'new'}', (d) => '${d['department'] ?? ''}'),
        if (isSuper)
          inbox(
            'donations',
            'donation',
            {'Pending', 'Success'},
            'createdAt',
            (d) => d['status'] == 'Pending' ? 'Donation to verify: ${naira(d['amount'])}' : 'New donation: ${naira(d['amount'])}',
            (d) => [d['donorName'] ?? 'Anonymous', d['fundTitle']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
          ),
        activity(),
      ]);
      out.sort((a, b) => b.at.compareTo(a.at));
      items = out.take(40).toList();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> markSeen() async {
    final newest = items == null || items!.isEmpty ? DateTime.now() : items!.first.at;
    if (seenAt != null && !newest.isAfter(seenAt!)) return;
    seenAt = newest;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, newest.millisecondsSinceEpoch);
  }
}
