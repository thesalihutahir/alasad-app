import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';

import '../../ui/format.dart';
import '../../ui/theme.dart';
import '../auth.dart';
import '../data.dart';
import '../schema.dart';
import 'about_screen.dart';
import 'content_screen.dart';
import 'editor_screen.dart';
import 'activity_sheet.dart';
import 'info_sheet.dart';
import 'flyer_screen.dart';
import 'kit.dart';
import 'live_screen.dart';
import 'newsletter_screen.dart';
import 'notify_screen.dart';
import 'recordings_screen.dart';
import 'scope.dart';
import '../errors.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final p = data.profile;
    Widget item(IconData icon, String title, Widget page, {String cap = '', String note = ''}) {
      final allowed = cap.isEmpty || data.can(cap);
      return Row2(
        dense: true,
        leading: IconBubble(icon, size: 36),
        title: title,
        subtitle: note,
        locked: !allowed,
        onTap: () => allowed ? pushFull(context, page) : toast(context, 'Only Super Admins can open $title.'),
      );
    }

    return AdminPage(
      leading: const Expanded(child: SizedBox()),
      actions: [Image.asset('assets/images/logo.png', height: 34)],
      children: [
        CardList(
          children: [
            Row2(
              leading: Avatar(p?.name ?? '', size: 50, dark: true, photoUrl: p?.photoURL),
              title: p?.name ?? '',
              subtitle: '${p?.roleLabel ?? ''} · ${p?.email ?? ''}',
              onTap: () => push(context, const ProfileScreen()),
            ),
          ],
        ),
        const Eyebrow('Engagement'),
        CardList(
          children: [
            item(Icons.live_tv_outlined, 'Go live', kIsWeb ? const WebLiveSoon() : const LiveScreen(), note: kIsWeb ? 'Lives are made from an Android phone' : 'Facebook, YouTube, Instagram, TikTok'),
            if (!kIsWeb) item(Icons.video_library_outlined, 'Recordings', const RecordingsScreen(), note: 'Lives and offline recordings kept on this phone'),
            item(Icons.tune_rounded, 'Live control', const LiveControlScreen(), note: 'Change the lower third from this phone'),
            item(Icons.format_quote_rounded, 'Quote flyers', const FlyerScreen(), note: 'Type a quote, get a flyer to share or post'),
            item(Icons.send_outlined, 'App notifications', const NotifyScreen(), cap: 'push.send'),
            item(Icons.mark_email_read_outlined, 'Send a newsletter', const NewsletterScreen(), cap: 'newsletter.send', note: 'Email to everyone who subscribed'),
            item(Icons.volunteer_activism_outlined, 'Donations', const DonationsScreen(), cap: 'finance.read'),
          ],
        ),
        const Eyebrow('Website'),
        CardList(
          children: [
            for (final e in settingsPages.entries)
              item(
                e.value.icon,
                e.value.label,
                EditorScreen(def: e.value, id: e.key),
                cap: 'settings.read',
              ),
            item(Icons.info_outline_rounded, 'About the foundation', const AboutEditorScreen(), cap: 'settings.read'),
            item(Icons.format_quote_rounded, 'Chairman\'s message', const ChairmanEditorScreen(), cap: 'settings.read'),
            item(Icons.handshake_outlined, 'Partners', const PartnersScreen(), cap: 'settings.read'),
            item(Icons.groups_outlined, 'Media team', DirectoryScreen(def: collections['team_members']!), cap: 'directory.read'),
            item(Icons.workspace_premium_outlined, 'Leadership', DirectoryScreen(def: collections['leadership_members']!), cap: 'directory.read'),
          ],
        ),
        const Eyebrow('Administration'),
        CardList(
          children: [
            item(Icons.shield_outlined, 'Admins & roles', const AdminsScreen(), cap: 'admins.read'),
            item(Icons.monitor_heart_outlined, 'Activity log', const ActivityScreen(), cap: 'audit.own'),
            item(Icons.delete_outline_rounded, 'Trash', const TrashScreen(), cap: 'trash.restore'),
            item(Icons.storage_rounded, 'Storage health', const StorageScreen(), cap: 'storage.health'),
          ],
        ),
        const SizedBox(height: 18),
        Center(
          child: TextButton.icon(
            onPressed: () async {
              if (await confirm(context, title: 'Sign out?', action: 'Sign out')) await data.signOut();
            },
            icon: const Icon(Icons.logout_rounded, size: 18, color: Color(0xFFB54A2A)),
            label: const Text(
              'Sign out',
              style: TextStyle(color: Color(0xFFB54A2A), fontWeight: FontWeight.w700),
            ),
          ),
        ),
        // The privacy policy (website and both apps share one text).
        Center(
          child: TextButton(
            onPressed: () => launchUrl(Uri.parse('${AppConfig.siteUrl}/terms-and-policies#privacy'), mode: LaunchMode.externalApplication),
            child: const Text('Privacy policy', style: TextStyle(color: Brand.muted, fontSize: 12.5)),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- profile ------

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _name = TextEditingController(text: AdminScope.read(context).profile?.displayName ?? '');
  bool _busy = false;
  bool _bioAvailable = false;

  @override
  void initState() {
    super.initState();
    AdminAuth.biometricAvailable().then((v) => mounted ? setState(() => _bioAvailable = v) : null);
  }

  Future<void> _saveName() async {
    final data = AdminScope.read(context);
    setState(() => _busy = true);
    try {
      await data.api.post('/api/admin/users', {'action': 'updateProfile', 'displayName': _name.text.trim()});
      await data.startSession();
      if (mounted) toast(context, 'Profile updated.');
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final p = data.profile;
    return AdminPage(
      title: 'My profile',
      children: [
        Center(child: Avatar(p?.name ?? '', size: 76, dark: true, photoUrl: p?.photoURL)),
        const SizedBox(height: 10),
        Center(
          child: Text(p?.email ?? '', style: const TextStyle(color: Brand.muted)),
        ),
        const SizedBox(height: 4),
        Center(child: StatusPill(p?.roleLabel ?? '')),
        const Eyebrow('Display name'),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Brand.line),
          ),
          child: TextField(
            controller: _name,
            decoration: const InputDecoration(border: InputBorder.none),
          ),
        ),
        const SizedBox(height: 10),
        GoldButton('Save name', busy: _busy, onTap: _saveName),
        const Eyebrow('Security'),
        CardList(
          children: [
            Row2(
              leading: const IconBubble(Icons.fingerprint_rounded, size: 36),
              title: 'Unlock with fingerprint',
              subtitle: _bioAvailable ? 'Instead of your password when the app opens' : 'Not available on this phone',
              trailing: Switch(
                value: data.auth.biometricEnabled,
                activeTrackColor: Brand.gold,
                onChanged: !_bioAvailable
                    ? null
                    : (v) async {
                        if (v && !await AdminAuth.unlock()) return;
                        await data.auth.setBiometric(v);
                        if (mounted) setState(() {});
                      },
              ),
            ),
            Row2(
              leading: const IconBubble(Icons.key_rounded, size: 36),
              title: 'Change password',
              subtitle: 'We email you a secure link',
              onTap: () async {
                await data.auth.sendPasswordReset(p?.email ?? data.auth.email);
                if (context.mounted) toast(context, 'A password reset link has been sent to ${p?.email ?? 'your email'}.');
              },
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- activity -----

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  final List<Map<String, dynamic>> _rows = [];
  String? _cursor = '';
  bool _loading = false;
  String? _error;
  String _q = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _more());
  }

  Future<void> _more({bool reset = false}) async {
    if (_loading || (_cursor == null && !reset)) return;
    if (reset) {
      _rows.clear();
      _cursor = '';
    }
    setState(() => _loading = true);
    try {
      final r = await AdminScope.read(context).api.audit(cursor: _cursor ?? '', q: _q);
      _rows.addAll([for (final e in (r['entries'] as List? ?? const [])) (e as Map).cast<String, dynamic>()]);
      _cursor = r['nextCursor'] as String?;
      _error = null;
    } catch (e) {
      _error = plainError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  IconData _icon(String cat) => switch (cat) {
    'auth' => Icons.login_rounded,
    'security' => Icons.shield_outlined,
    'media' => Icons.perm_media_outlined,
    'finance' => Icons.volunteer_activism_outlined,
    'settings' => Icons.tune_rounded,
    'admin' || 'admins' => Icons.manage_accounts_outlined,
    'content' => Icons.edit_note_rounded,
    'system' => Icons.settings_suggest_outlined,
    _ => Icons.edit_note_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Activity log',
      onRefresh: () => _more(reset: true),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
          child: TextField(
            textInputAction: TextInputAction.search,
            onSubmitted: (v) {
              _q = v.trim();
              _more(reset: true);
            },
            decoration: const InputDecoration(
              border: InputBorder.none,
              hintText: 'Search the log',
              prefixIcon: Icon(Icons.search_rounded, color: Brand.muted),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null && _rows.isEmpty)
          ErrorPanel(_error!, onRetry: () => _more(reset: true))
        else if (_rows.isEmpty && _loading)
          const SkeletonCard()
        else if (_rows.isEmpty)
          const EmptyPanel('No activity found.', icon: Icons.history_rounded)
        else ...[
          CardList(
            children: [
              for (final e in _rows)
                Row2(
                  leading: IconBubble(_icon('${e['category'] ?? ''}'), size: 36),
                  title: '${e['summary'] ?? e['action'] ?? ''}',
                  subtitle: [
                    e['actorName'],
                    ago(asDate(e['createdAt'])),
                    if (e['outcome'] != null && e['outcome'] != 'success') activityOutcomeLabel('${e['outcome']}'),
                  ].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
                  bold: false,
                  onTap: () => showActivitySheet(context, e),
                ),
            ],
          ),
          if (_cursor != null) ...[
            const SizedBox(height: 12),
            Center(
              child: _loading
                  ? const CircularProgressIndicator(color: Brand.gold)
                  : TextButton(
                      onPressed: _more,
                      child: const Text(
                        'Load more',
                        style: TextStyle(color: Brand.gold, fontWeight: FontWeight.w700),
                      ),
                    ),
            ),
          ],
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- trash --------

class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});
  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  List<Map<String, dynamic>>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final r = await AdminScope.read(context).api.get('/api/admin/trash');
      setState(() {
        _rows = [for (final x in (r['items'] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
        _error = null;
      });
    } catch (e) {
      setState(() => _error = plainError(e));
    }
  }

  Future<void> _act(String action, [Map<String, dynamic>? item]) async {
    final data = AdminScope.read(context);
    if (action != 'restore') {
      final ok = await confirm(
        context,
        title: action == 'empty' ? 'Empty the Trash?' : 'Delete forever?',
        message: action == 'empty' ? 'Everything in the Trash and its files are deleted for good.' : '"${item?['title']}" and its files are deleted for good.',
        action: 'Delete forever',
        danger: true,
      );
      if (!ok) return;
    }
    try {
      await data.api.post('/api/admin/trash', {'action': action, if (item != null) 'path': item['path']});
      if (item != null) data.invalidate('${item['collection']}');
      if (mounted) toast(context, action == 'restore' ? 'Restored.' : 'Deleted forever.');
      _load();
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final rows = _rows;
    final purge = data.can('trash.purge');
    return AdminPage(
      title: 'Trash',
      onRefresh: _load,
      actions: [if (purge && (rows?.isNotEmpty ?? false)) RoundButton(icon: Icons.delete_forever_outlined, tooltip: 'Empty trash', color: const Color(0xFFB54A2A), onTap: () => _act('empty'))],
      children: [
        const Text('Deleted items stay here for 30 days, then they are removed with their files.', style: TextStyle(color: Brand.muted, fontSize: 12.5)),
        const SizedBox(height: 12),
        if (_error != null)
          ErrorPanel(_error!, onRetry: _load)
        else if (rows == null)
          const SkeletonCard()
        else if (rows.isEmpty)
          const EmptyPanel('The Trash is empty.', icon: Icons.delete_outline_rounded)
        else
          CardList(
            spaced: true,
            children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                  child: Row(
                    children: [
                      IconBubble(collections[r['collection']]?.icon ?? Icons.description_outlined, size: 38),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r['title']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
                            ),
                            Text(
                              '${r['label']} · ${r['daysLeft']} days left${'${r['trashedBy'] ?? ''}'.isEmpty ? '' : ' · ${r['trashedBy']}'}',
                              style: const TextStyle(fontSize: 12, color: Brand.muted),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => _act('restore', r),
                        child: const Text(
                          'Restore',
                          style: TextStyle(color: Brand.gold, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (purge)
                        IconButton(
                          tooltip: 'Delete forever',
                          icon: const Icon(Icons.close_rounded, color: Color(0xFFB54A2A)),
                          onPressed: () => _act('purge', r),
                        ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- directories --

/// Media team / Leadership (Super Admins edit; every admin can view).
class DirectoryScreen extends StatefulWidget {
  const DirectoryScreen({super.key, required this.def});
  final CollectionDef def;
  @override
  State<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends State<DirectoryScreen> {
  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final def = widget.def;
    return AdminPage(
      title: def.plural,
      onRefresh: () => data.list(def.id, orderBy: def.orderBy, force: true),
      fab: data.can(def.writeCap)
          ? FabPill(
              label: 'Add ${def.label.toLowerCase()}',
              onTap: () async {
                if (await pushFull<bool>(context, EditorScreen(def: def)) == true) data.invalidate(def.id);
              },
            )
          : null,
      children: [
        CollectionList(def: def),
        const SizedBox(height: 70),
      ],
    );
  }
}

// ---------------------------------------------------------------- donations ----

class DonationsScreen extends StatefulWidget {
  const DonationsScreen({super.key});
  @override
  State<DonationsScreen> createState() => _DonationsScreenState();
}

class _DonationsScreenState extends State<DonationsScreen> {
  int _tab = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool force = false}) async {
    try {
      await AdminScope.read(context).list('donations', force: force);
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    }
  }

  String _naira(num v) {
    final s = v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return '₦$s';
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final all = data.cached('donations');
    final rows = all?.where((d) => _tab == 0 || (_tab == 1 && d['status'] == 'Pending') || (_tab == 2 && d['status'] == 'Success')).toList();
    final raised = (all ?? const []).where((d) => d['status'] == 'Success').fold<double>(0, (a, d) => a + (double.tryParse('${d['amount'] ?? 0}') ?? 0));
    final funds = collections['donation_funds']!;
    return AdminPage(
      title: 'Donations',
      onRefresh: () => _load(force: true),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(24)),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TOTAL CONFIRMED',
                      style: TextStyle(fontSize: 10.5, letterSpacing: 2, fontWeight: FontWeight.w700, color: Brand.gold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      all == null ? '…' : _naira(raised),
                      style: const TextStyle(fontFamily: 'Agency', fontSize: 32, color: Brand.sand, fontFamilyFallback: ['Lato']),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${(all ?? const []).where((d) => d['status'] == 'Pending').length}',
                    style: const TextStyle(fontFamily: 'Agency', fontSize: 28, color: Brand.gold),
                  ),
                  Text('to confirm', style: TextStyle(fontSize: 11.5, color: Brand.sand.withValues(alpha: 0.65))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        CardList(
          children: [
            Row2(
              leading: const IconBubble(Icons.volunteer_activism_outlined, size: 36),
              title: 'Donation funds',
              subtitle: 'Causes donors can give to',
              onTap: () => push(context, DirectoryScreen(def: funds)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ChipBar(labels: const ['All', 'To confirm', 'Confirmed'], selected: _tab, onSelect: (i) => setState(() => _tab = i)),
        const SizedBox(height: 12),
        if (_error != null)
          ErrorPanel(_error!, onRetry: () => _load(force: true))
        else if (rows == null)
          const SkeletonCard()
        else if (rows.isEmpty)
          const EmptyPanel('No donations here.', icon: Icons.volunteer_activism_outlined)
        else
          CardList(
            spaced: true,
            children: [
              for (final d in rows.take(300))
                Row2(
                  leading: Avatar('${d['donorName'] ?? '?'}'),
                  title: '${_naira(double.tryParse('${d['amount'] ?? 0}') ?? 0)} · ${d['donorName'] ?? 'Anonymous'}',
                  subtitle: [d['fundTitle'], ago(asDate(d['createdAt']))].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
                  trailing: StatusPill('${d['status'] ?? ''}'),
                  onTap: () {
                    final data = AdminScope.read(context);
                    showInfoSheet<void>(
                      context,
                      (_) => AdminScope(
                        data: data,
                        child: _DonationScreen(d: d, naira: _naira),
                      ),
                    ).then((_) => _load(force: true));
                  },
                ),
            ],
          ),
      ],
    );
  }
}

class _DonationScreen extends StatefulWidget {
  const _DonationScreen({required this.d, required this.naira});
  final Map<String, dynamic> d;
  final String Function(num) naira;
  @override
  State<_DonationScreen> createState() => _DonationScreenState();
}

class _DonationScreenState extends State<_DonationScreen> {
  bool _busy = false;

  Future<void> _set(String status) async {
    final data = AdminScope.read(context);
    final d = widget.d;
    final amount = widget.naira(double.tryParse('${d['amount'] ?? 0}') ?? 0);
    final ok = await confirm(
      context,
      title: status == 'Success' ? 'Confirm payment received?' : 'Void this donation?',
      message: status == 'Success' ? 'Mark $amount from ${d['donorName'] ?? 'this donor'} as received.' : 'The record is kept but no longer counts towards totals.',
      action: status == 'Success' ? 'Yes, confirm' : 'Void',
      danger: status != 'Success',
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final p = data.profile;
      await data.api.update('donations/${d['id']}', {
        'status': status,
        if (status == 'Success') ...{
          'verifiedAt': {'__sv': 'ts'},
          'verifiedByUid': p?.uid,
          'verifiedByEmail': p?.email,
        },
        if (status == 'Voided') ...{
          'voidedAt': {'__sv': 'ts'},
          'voidedByUid': p?.uid,
          'voidedByEmail': p?.email,
        },
      });
      if (mounted) {
        toast(context, status == 'Success' ? 'Donation confirmed.' : 'Donation voided.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _label(String key) {
    const named = {
      'donorName': 'Donor',
      'donorEmail': 'Email',
      'donorPhone': 'Phone',
      'fundTitle': 'Fund',
      'reference': 'Reference',
      'createdAt': 'Date',
      'verifiedAt': 'Confirmed',
      'voidedAt': 'Voided',
    };
    if (named.containsKey(key)) return named[key]!;
    final spaced = key.replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}').replaceAll('_', ' ');
    return spaced.isEmpty ? key : spaced[0].toUpperCase() + spaced.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final data = AdminScope.of(context);
    final canWrite = data.can('finance.write');
    const skip = {'id', 'amount', 'status', 'updatedAt', 'updatedBy', 'fundId'};
    const first = ['donorName', 'fundTitle', 'reference', 'createdAt'];
    final keys = [...first.where(d.containsKey), ...d.keys.where((k) => !first.contains(k))].where((k) => !skip.contains(k) && '${d[k] ?? ''}'.isNotEmpty && d[k] is! Map);
    final status = '${d['status'] ?? ''}';
    return InfoSheet(
      kicker: 'Transaction details',
      title: widget.naira(double.tryParse('${d['amount'] ?? 0}') ?? 0),
      chips: [status],
      facts: [
        for (final k in keys)
          InfoFact(
            _label(k),
            d[k] is DateTime ? watDateTime(d[k] as DateTime) : (d[k] is List ? (d[k] as List).join(', ') : '${d[k]}'),
            wide: d[k] is DateTime || k.toLowerCase().contains('email') || k == 'reference',
            copy: k == 'reference' || k.toLowerCase().contains('email') || k.toLowerCase().contains('phone'),
          ),
      ],
      actions: [
        if (canWrite && status != 'Voided') InfoAction(Icons.block_rounded, 'Void', _busy ? () {} : () => _set('Voided'), tone: InfoTone.danger),
        if (canWrite && status == 'Pending') InfoAction(Icons.check_circle_outline_rounded, _busy ? 'Saving…' : 'Confirm received', _busy ? () {} : () => _set('Success'), tone: InfoTone.primary),
      ],
    );
  }
}

// ---------------------------------------------------------------- admins -------

class AdminsScreen extends StatefulWidget {
  const AdminsScreen({super.key});
  @override
  State<AdminsScreen> createState() => _AdminsScreenState();
}

class _AdminsScreenState extends State<AdminsScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool force = false}) async {
    try {
      await AdminScope.read(context).list('users', force: force);
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    }
  }

  Future<void> _run(Map<String, dynamic> body, String done) async {
    final data = AdminScope.read(context);
    try {
      final r = await data.api.post('/api/admin/users', body);
      if (!mounted) return;
      if (body['action'] == 'invite' || body['action'] == 'resend') {
        final link = '${r['inviteLink'] ?? ''}';
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: Brand.sand,
            title: const Text(
              'Invitation ready',
              style: TextStyle(fontFamily: 'Agency', fontSize: 24, color: Brand.brownDark),
            ),
            content: Text(
              r['emailSent'] == true ? 'We emailed the invitation to ${r['email'] ?? body['email'] ?? 'them'}.' : 'Email is not set up, so share this link with them yourself:\n\n$link',
              style: const TextStyle(color: Brand.brown),
            ),
            actions: [
              if (link.isNotEmpty)
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: link));
                    Navigator.pop(c);
                  },
                  child: const Text('Copy link', style: TextStyle(color: Brand.gold)),
                ),
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Done', style: TextStyle(color: Brand.brownDark)),
              ),
            ],
          ),
        );
      } else {
        toast(context, done);
      }
      _load(force: true);
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    }
  }

  Future<void> _invite() async {
    final name = TextEditingController();
    final email = TextEditingController();
    var role = 'admin';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Brand.sand,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Invite an administrator',
                style: TextStyle(fontFamily: 'Agency', fontSize: 26, color: Brand.brownDark),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name', filled: true, fillColor: Colors.white),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email', filled: true, fillColor: Colors.white),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final r in const [('admin', 'Admin'), ('super_admin', 'Super Admin')]) ...[
                    ChoiceChip(label: Text(r.$2), selected: role == r.$1, onSelected: (_) => setS(() => role = r.$1)),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              GoldButton('Send invitation', onTap: () => Navigator.pop(c, true)),
            ],
          ),
        ),
      ),
    );
    if (ok == true && email.text.trim().isNotEmpty) {
      await _run({'action': 'invite', 'email': email.text.trim(), 'displayName': name.text.trim(), 'role': role}, 'Invitation sent.');
    }
  }

  Future<void> _manage(Map<String, dynamic> u) async {
    final data = AdminScope.read(context);
    final me = data.profile;
    if (u['isPrimary'] == true || u['id'] == me?.uid) {
      toast(context, u['isPrimary'] == true ? 'The primary Super Admin cannot be changed.' : 'You cannot change your own access here.');
      return;
    }
    final status = '${u['status'] ?? ''}';
    final role = '${u['role'] ?? ''}';
    final actions = <(String, String, Map<String, dynamic>, bool)>[
      if (status == 'invited') ('Resend invitation', 'Invitation sent.', {'action': 'resend', 'uid': u['id']}, false),
      if (role == 'admin' && status == 'active') ('Make Super Admin', 'Role updated.', {'action': 'setRole', 'uid': u['id'], 'role': 'super_admin'}, false),
      if (role == 'super_admin' && status == 'active') ('Make Admin', 'Role updated.', {'action': 'setRole', 'uid': u['id'], 'role': 'admin'}, false),
      if (status == 'active') ('Suspend', 'Suspended.', {'action': 'suspend', 'uid': u['id']}, true),
      if (status == 'suspended') ('Reactivate', 'Reactivated.', {'action': 'reactivate', 'uid': u['id']}, false),
      if (status != 'revoked') ('Revoke access', 'Access revoked.', {'action': 'revoke', 'uid': u['id']}, true),
    ];
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Brand.sand,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                '${u['displayName'] ?? u['email']}',
                style: const TextStyle(fontFamily: 'Agency', fontSize: 24, color: Brand.brownDark),
              ),
            ),
            for (var i = 0; i < actions.length; i++)
              ListTile(
                title: Text(
                  actions[i].$1,
                  style: TextStyle(color: actions[i].$4 ? const Color(0xFFB54A2A) : Brand.brownDark, fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.pop(c, i),
              ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final a = actions[picked];
    if (a.$4 && !await confirm(context, title: '${a.$1}?', action: a.$1, danger: true)) return;
    await _run(a.$3, a.$2);
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final rows = data.cached('users')?.where((u) => u['status'] != 'revoked' || true).toList();
    final canManage = data.can('admins.manage');
    return AdminPage(
      title: 'Admins & roles',
      onRefresh: () => _load(force: true),
      fab: canManage ? FabPill(label: 'Invite', icon: Icons.person_add_alt_rounded, onTap: _invite) : null,
      children: [
        if (_error != null)
          ErrorPanel(_error!, onRetry: () => _load(force: true))
        else if (rows == null)
          const SkeletonCard()
        else
          CardList(
            spaced: true,
            children: [
              for (final u in rows)
                Row2(
                  leading: Avatar('${u['displayName'] ?? u['email'] ?? '?'}', dark: u['role'] == 'super_admin', photoUrl: '${u['photoURL'] ?? ''}'),
                  title: '${u['displayName'] ?? ''}'.isEmpty ? '${u['email'] ?? ''}' : '${u['displayName']}',
                  subtitle: [
                    u['isPrimary'] == true ? 'Primary Super Admin' : (u['role'] == 'super_admin' ? 'Super Admin' : 'Admin'),
                    if (asDate(u['lastLoginAt']) != null) 'last seen ${ago(asDate(u['lastLoginAt']))}',
                  ].join(' · '),
                  trailing: StatusPill('${u['status'] ?? ''}'),
                  onTap: canManage ? () => _manage(u) : null,
                ),
            ],
          ),
        const SizedBox(height: 70),
      ],
    );
  }
}

// ---------------------------------------------------------------- storage ------

class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key});
  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  Map<String, dynamic>? _scan;
  String? _error;
  final Set<String> _picked = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _scan = null;
      _error = null;
    });
    try {
      final r = await AdminScope.read(context).api.get('/api/admin/storage');
      setState(() => _scan = r);
    } catch (e) {
      setState(() => _error = plainError(e));
    }
  }

  Future<void> _delete() async {
    final data = AdminScope.read(context);
    if (!await confirm(context, title: 'Delete ${_picked.length} unused file(s)?', message: 'No page uses these files. They are deleted for good.', action: 'Delete', danger: true)) return;
    setState(() => _busy = true);
    try {
      final r = await data.api.post('/api/admin/storage', {'action': 'delete', 'paths': _picked.toList()});
      if (mounted) toast(context, '${r['deleted'] ?? 0} file(s) deleted.');
      _picked.clear();
      _load();
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _scan;
    final orphans = [for (final o in (s?['orphans'] as List? ?? const [])) (o as Map).cast<String, dynamic>()];
    return AdminPage(
      title: 'Storage health',
      onRefresh: _load,
      bottom: _picked.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: GoldButton('Delete ${_picked.length} file(s)', danger: true, busy: _busy, onTap: _delete),
              ),
            ),
      children: [
        if (_error != null)
          ErrorPanel(_error!, onRetry: _load)
        else if (s == null)
          const SkeletonCard(rows: 3)
        else ...[
          Row(
            children: [
              _tile('${s['fileCount'] ?? 0}', 'Files'),
              const SizedBox(width: 10),
              _tile(formatBytes((s['totalBytes'] as num? ?? 0).toInt()), 'Used'),
              const SizedBox(width: 10),
              _tile('${s['orphanCount'] ?? orphans.length}', 'Unused'),
            ],
          ),
          Eyebrow('Unused files · ${formatBytes((s['orphanBytes'] as num? ?? 0).toInt())}'),
          if (orphans.isEmpty)
            const EmptyPanel('Every file is in use. Nothing to clean up.', icon: Icons.check_circle_outline_rounded)
          else
            CardList(
              children: [
                for (final o in orphans.take(200))
                  CheckboxListTile(
                    value: _picked.contains(o['path']),
                    activeColor: Brand.gold,
                    onChanged: (v) => setState(() => v == true ? _picked.add('${o['path']}') : _picked.remove(o['path'])),
                    title: Text(
                      '${o['path']}'.split('/').last,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, color: Brand.brownDark),
                    ),
                    subtitle: Text('${'${o['path']}'.split('/').first} · ${formatBytes((o['size'] as num? ?? 0).toInt())}', style: const TextStyle(fontSize: 12, color: Brand.muted)),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _tile(String v, String l) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          Text(
            v,
            style: const TextStyle(fontFamily: 'Agency', fontSize: 26, color: Brand.brownDark),
          ),
          Text(l, style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
        ],
      ),
    ),
  );
}

/// The browser version (iPhone/iPad): the live studio for browsers is being built.
class WebLiveSoon extends StatelessWidget {
  const WebLiveSoon({super.key});
  @override
  Widget build(BuildContext context) => const AdminPage(
    title: 'Go live',
    children: [EmptyPanel('Going live is done from an Android phone with the Admin app. From here you can use Live control and Live settings, and everything else.', icon: Icons.live_tv_outlined)],
  );
}
