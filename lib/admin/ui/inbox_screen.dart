import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/theme.dart';
import '../data.dart';
import 'kit.dart';
import 'scope.dart';

class InboxKind {
  const InboxKind({
    required this.label,
    required this.collection,
    required this.nameKey,
    required this.previewKey,
    required this.statuses,
    required this.fresh,
    this.orderBy = 'createdAt',
    this.heading = '',
  });
  final String label;
  final String collection;
  final String nameKey;
  final String previewKey;
  final List<String> statuses;

  /// The status of an item nobody has handled yet.
  final String fresh;
  final String orderBy;
  final String heading;
}

const inboxKinds = [
  InboxKind(label: 'Messages', collection: 'contact_messages', nameKey: 'fullName', previewKey: 'subject', statuses: ['New', 'Read', 'Replied', 'Archived'], fresh: 'New', heading: 'Contact message'),
  InboxKind(label: 'Comments', collection: 'comments', nameKey: 'author', previewKey: 'text', statuses: [], fresh: ''),
  InboxKind(
    label: 'Volunteers',
    collection: 'volunteers',
    nameKey: 'fullName',
    previewKey: 'department',
    statuses: ['Pending', 'Approved', 'Rejected'],
    fresh: 'Pending',
    orderBy: 'submittedAt',
    heading: 'Volunteer application',
  ),
  InboxKind(
    label: 'Partners',
    collection: 'partners',
    nameKey: 'organization',
    previewKey: 'contactPerson',
    statuses: ['Pending', 'Contacted', 'Partnered', 'Declined'],
    fresh: 'Pending',
    orderBy: 'submittedAt',
    heading: 'Partnership inquiry',
  ),
  InboxKind(label: 'Subscribers', collection: 'newsletter_subscribers', nameKey: 'email', previewKey: 'source', statuses: [], fresh: ''),
];

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => InboxScreenState();
}

class InboxScreenState extends State<InboxScreen> {
  int _tab = 0;
  List<Map<String, dynamic>>? _comments;
  String? _error;
  String _q = '';
  bool _searching = false;

  void show(int tab) {
    setState(() => _tab = tab);
    _load();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool force = false}) async {
    final data = AdminScope.read(context);
    final k = inboxKinds[_tab];
    setState(() => _error = null);
    try {
      if (k.collection == 'comments') {
        final r = await data.api.get('/api/admin/comments');
        if (mounted) setState(() => _comments = [for (final x in (r['comments'] as List? ?? const [])) (x as Map).cast<String, dynamic>()]);
      } else {
        await data.list(k.collection, orderBy: k.orderBy, force: force);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final k = inboxKinds[_tab];
    final counts = data.counts;
    String badge(InboxKind x) {
      final n = switch (x.collection) {
        'contact_messages' => counts['messages'] ?? 0,
        'volunteers' => counts['volunteers'] ?? 0,
        'partners' => counts['partners'] ?? 0,
        _ => 0,
      };
      return n > 0 ? '${x.label} · $n' : x.label;
    }

    final canRead = data.can(k.collection == 'comments' ? 'comments.moderate' : 'inbox.read');
    return AdminPage(
      bigTitle: _searching ? '' : 'Inbox',
      leading: _searching
          ? Expanded(
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _q = v.toLowerCase()),
                decoration: InputDecoration(
                  hintText: 'Search ${k.label.toLowerCase()}',
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: const Icon(Icons.search_rounded, color: Brand.muted),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                ),
              ),
            )
          : null,
      actions: [
        RoundButton(
          icon: _searching ? Icons.close_rounded : Icons.search_rounded,
          tooltip: 'Search',
          onTap: () => setState(() {
            _searching = !_searching;
            _q = '';
          }),
        ),
      ],
      onRefresh: () async {
        await _load(force: true);
        await data.attention();
      },
      children: [
        ChipBar(
          labels: [for (final x in inboxKinds) badge(x)],
          selected: _tab,
          onSelect: (i) {
            setState(() => _tab = i);
            _load();
          },
        ),
        const SizedBox(height: 14),
        if (!canRead)
          const EmptyPanel('You do not have permission to view this.', icon: Icons.lock_outline_rounded)
        else if (_error != null)
          ErrorPanel(_error!, onRetry: () => _load(force: true))
        else if (k.collection == 'comments')
          _commentsList()
        else
          _list(data, k),
      ],
    );
  }

  bool _match(Map<String, dynamic> d) => _q.isEmpty || d.values.any((v) => v is String && v.toLowerCase().contains(_q));

  Widget _list(AdminData data, InboxKind k) {
    final rows = data.cached(k.collection)?.where(_match).toList();
    if (rows == null) return const SkeletonCard();
    if (rows.isEmpty) return EmptyPanel('No ${k.label.toLowerCase()} yet.');
    return CardList(
      spaced: true,
      children: [
        for (final d in rows.take(300))
          _InboxRow(
            name: '${d[k.nameKey] ?? d['name'] ?? d['email'] ?? 'Unknown'}',
            preview: '${d[k.previewKey] ?? d['message'] ?? ''}',
            when: asDate(d[k.orderBy] ?? d['createdAt']),
            unread: k.fresh.isNotEmpty && '${d['status'] ?? k.fresh}' == k.fresh,
            status: k.statuses.isEmpty ? '${d['status'] ?? ''}' : '',
            onTap: () async {
              await pushFull(context, InboxItemScreen(kind: k, item: d));
              if (mounted) {
                await data.list(k.collection, orderBy: k.orderBy, force: true).catchError((_) => <Map<String, dynamic>>[]);
                data.attention();
              }
            },
          ),
      ],
    );
  }

  Widget _commentsList() {
    final rows = _comments?.where(_match).toList();
    if (rows == null) return const SkeletonCard();
    if (rows.isEmpty) return const EmptyPanel('No comments yet.', icon: Icons.chat_bubble_outline_rounded);
    return CardList(
      spaced: true,
      children: [
        for (final c in rows)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Avatar('${c['author'] ?? '?'}'),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${c['author'] ?? 'Anonymous'}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Brand.brownDark),
                      ),
                      const SizedBox(height: 2),
                      Text('${c['text'] ?? ''}', style: const TextStyle(fontSize: 13.5, color: Brand.brown, height: 1.4)),
                      const SizedBox(height: 4),
                      Text('On "${c['on'] ?? ''}" · ${ago(asDate(c['createdAt']))}', style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Delete comment',
                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFB54A2A)),
                  onPressed: () async {
                    final data = AdminScope.read(context);
                    if (!await confirm(context, title: 'Delete this comment?', message: 'It is removed from the website and the app. This cannot be undone.', action: 'Delete', danger: true)) return;
                    try {
                      await data.api.post('/api/admin/comments', {'action': 'delete', 'path': c['path']});
                      setState(() => _comments!.remove(c));
                    } catch (e) {
                      if (mounted) toast(context, '$e');
                    }
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({required this.name, required this.preview, required this.when, required this.unread, required this.onTap, this.status = ''});
  final String name;
  final String preview;
  final DateTime? when;
  final bool unread;
  final VoidCallback onTap;
  final String status;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: unread ? FontWeight.w700 : FontWeight.w400, fontSize: 14.5, color: Brand.brownDark),
                      ),
                    ),
                    Text(ago(when), style: const TextStyle(fontSize: 12, color: Brand.muted)),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: unread ? Brand.brown : Brand.muted),
                      ),
                    ),
                    if (unread)
                      Container(
                        width: 9,
                        height: 9,
                        margin: const EdgeInsets.only(left: 8),
                        decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle),
                      ),
                    if (status.isNotEmpty) StatusPill(status),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// One message / application / inquiry: every field, reply shortcuts and status.
class InboxItemScreen extends StatefulWidget {
  const InboxItemScreen({super.key, required this.kind, required this.item});
  final InboxKind kind;
  final Map<String, dynamic> item;
  @override
  State<InboxItemScreen> createState() => _InboxItemScreenState();
}

class _InboxItemScreenState extends State<InboxItemScreen> {
  late Map<String, dynamic> d = {...widget.item};
  bool _busy = false;

  static const _hidden = {'id', 'status', 'createdAt', 'submittedAt', 'updatedAt', 'updatedBy', 'createdBy', 'trashed', 'honeypot', 'website_hp', 'ip', 'userAgent', 'source'};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Opening a new message marks it as read (Super Admins, as on the website).
      final k = widget.kind;
      if (k.collection == 'contact_messages' && '${d['status'] ?? 'New'}' == 'New' && AdminScope.read(context).can('inbox.write')) _setStatus('Read', quiet: true);
    });
  }

  Future<void> _setStatus(String s, {bool quiet = false}) async {
    final data = AdminScope.read(context);
    setState(() => _busy = true);
    try {
      await data.api.update('${widget.kind.collection}/${d['id']}', {'status': s});
      setState(() => d['status'] = s);
      if (!quiet && mounted) toast(context, 'Marked as $s.');
    } catch (e) {
      if (!quiet && mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final data = AdminScope.read(context);
    if (!await confirm(context, title: 'Delete this ${widget.kind.heading.isEmpty ? 'item' : widget.kind.heading.toLowerCase()}?', message: 'This cannot be undone.', action: 'Delete', danger: true)) {
      return;
    }
    try {
      await data.api.delete('${widget.kind.collection}/${d['id']}');
      if (mounted) {
        toast(context, 'Deleted.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  String get _phone => '${d['phone'] ?? d['phoneNumber'] ?? d['whatsapp'] ?? ''}'.trim();
  String get _email => '${d['email'] ?? ''}'.trim();

  String _waNumber(String p) {
    var digits = p.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0') && digits.length == 11) digits = '234${digits.substring(1)}';
    return digits;
  }

  Future<void> _open(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) toast(context, 'No app on this phone can open that.');
  }

  String _label(String key) {
    final spaced = key.replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}').replaceAll('_', ' ');
    return spaced.isEmpty ? key : spaced[0].toUpperCase() + spaced.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final k = widget.kind;
    final canWrite = data.can('inbox.write');
    final name = '${d[k.nameKey] ?? d['name'] ?? 'Unknown'}';
    final subject = '${d['subject'] ?? d['type'] ?? d['department'] ?? ''}';
    final body = '${d['message'] ?? d['proposal'] ?? d['reason'] ?? d['motivation'] ?? ''}';
    final extra = d.entries.where((e) => !_hidden.contains(e.key) && !['message', 'proposal', 'subject', k.nameKey, 'email', 'phone'].contains(e.key) && '${e.value ?? ''}'.isNotEmpty).toList();
    return AdminPage(
      padBottom: 30,
      actions: [
        if (canWrite && k.collection == 'contact_messages') RoundButton(icon: Icons.mark_email_read_outlined, tooltip: 'Mark as replied', onTap: () => _setStatus('Replied')),
        if (canWrite) RoundButton(icon: Icons.delete_outline_rounded, tooltip: 'Delete', color: const Color(0xFFB54A2A), onTap: _delete),
      ],
      children: [
        Text(
          k.heading.toUpperCase(),
          style: const TextStyle(fontSize: 10.5, letterSpacing: 2, fontWeight: FontWeight.w700, color: Brand.gold),
        ),
        const SizedBox(height: 6),
        Text(
          subject.isEmpty ? name : subject,
          style: const TextStyle(fontFamily: 'Agency', fontSize: 28, height: 1.05, color: Brand.brownDark),
        ),
        const SizedBox(height: 16),
        CardList(
          children: [
            Row2(
              leading: Avatar(name, size: 46),
              title: name,
              subtitle: [_email, _phone].where((x) => x.isNotEmpty).join(' · '),
              trailing: '${d['status'] ?? ''}'.isEmpty ? null : StatusPill('${d['status']}'),
            ),
          ],
        ),
        if (body.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(body, style: const TextStyle(fontSize: 14.5, height: 1.6, color: Brand.brown)),
                const SizedBox(height: 12),
                Text('Received ${ago(asDate(d[k.orderBy] ?? d['createdAt']))}', style: const TextStyle(fontSize: 12, color: Brand.muted)),
              ],
            ),
          ),
        ],
        if (extra.isNotEmpty) ...[
          const Eyebrow('Details'),
          CardList(
            children: [
              for (final e in extra)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(_label(e.key), style: const TextStyle(fontSize: 12.5, color: Brand.muted)),
                      ),
                      Expanded(
                        child: SelectableText(
                          e.value is List ? (e.value as List).join(', ') : (e.value is DateTime ? ago(e.value as DateTime) : '${e.value}'),
                          style: const TextStyle(fontSize: 13.5, color: Brand.brownDark),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        if (_email.isNotEmpty || _phone.isNotEmpty) ...[
          const Eyebrow('Reply'),
          Row(
            children: [
              if (_email.isNotEmpty)
                _ReplyButton(
                  Icons.mail_outline_rounded,
                  'Email',
                  () => _open(Uri(scheme: 'mailto', path: _email, queryParameters: {'subject': 'Re: ${subject.isEmpty ? 'Al-Asad Education Foundation' : subject}'})),
                ),
              if (_phone.isNotEmpty) ...[
                _ReplyButton(Icons.chat_outlined, 'WhatsApp', () => _open(Uri.parse('https://wa.me/${_waNumber(_phone)}'))),
                _ReplyButton(Icons.call_outlined, 'Call', () => _open(Uri(scheme: 'tel', path: _phone))),
              ],
            ],
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text("Opens your phone's mail, WhatsApp or dialler", style: TextStyle(fontSize: 12, color: Brand.muted)),
          ),
        ],
        if (k.statuses.isNotEmpty) ...[
          Eyebrow(canWrite ? 'Status' : 'Status (Super Admins can change it)'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in k.statuses)
                ChoiceChip(
                  label: Text(s, style: TextStyle(fontSize: 12.5, color: '${d['status'] ?? k.fresh}' == s ? Colors.white : Brand.brownDark)),
                  selected: '${d['status'] ?? k.fresh}' == s,
                  onSelected: canWrite && !_busy ? (_) => _setStatus(s) : null,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ReplyButton extends StatelessWidget {
  const _ReplyButton(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: [
                IconBubble(icon),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
