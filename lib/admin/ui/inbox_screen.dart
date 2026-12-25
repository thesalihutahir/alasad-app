import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/theme.dart';
import '../data.dart';
import 'info_sheet.dart';
import 'kit.dart';
import 'newsletter_screen.dart';
import 'scope.dart';
import '../errors.dart';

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
    statuses: ['New', 'Contacted', 'Partnered', 'Declined'],
    fresh: 'New',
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
      if (mounted) setState(() => _error = plainError(e));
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
        else ...[
          if (k.collection == 'newsletter_subscribers' && data.can('newsletter.send'))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: GoldButton('Send a newsletter', icon: Icons.mark_email_read_outlined, onTap: () => pushFull(context, const NewsletterScreen())),
            ),
          _list(data, k),
        ],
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
              await showInboxItem(context, k, d);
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
                      if (mounted) toast(context, plainError(e));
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
/// Opens one inbox item (message, application, inquiry) in a details modal,
/// like the website admin's "Application Details" modal.
Future<void> showInboxItem(BuildContext context, InboxKind kind, Map<String, dynamic> item) {
  final data = AdminScope.read(context);
  return showInfoSheet<void>(
    context,
    (_) => AdminScope(
      data: data,
      child: InboxItemSheet(kind: kind, item: item),
    ),
  );
}

class InboxItemSheet extends StatefulWidget {
  const InboxItemSheet({super.key, required this.kind, required this.item});
  final InboxKind kind;
  final Map<String, dynamic> item;
  @override
  State<InboxItemSheet> createState() => _InboxItemSheetState();
}

class _InboxItemSheetState extends State<InboxItemSheet> {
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
      widget.item['status'] = s;
      if (mounted) setState(() => d['status'] = s);
      if (!quiet && mounted) toast(context, 'Marked as $s.');
    } catch (e) {
      if (!quiet && mounted) toast(context, plainError(e));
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
      if (mounted) toast(context, plainError(e));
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

  String _value(dynamic v) {
    if (v is List) return v.join(', ');
    if (v is bool) return v ? 'Yes' : 'No';
    final dt = v is DateTime ? v : null;
    return dt != null ? watDateTime(dt) : '$v';
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final k = widget.kind;
    final canWrite = data.can('inbox.write');
    final name = '${d[k.nameKey] ?? d['name'] ?? 'Unknown'}';
    final subject = '${d['subject'] ?? ''}';
    final body = '${d['message'] ?? d['proposal'] ?? d['reason'] ?? d['motivation'] ?? ''}';
    final skip = {..._hidden, 'message', 'proposal', 'reason', 'motivation', 'subject', k.nameKey, 'email', 'phone', 'phoneNumber', 'whatsapp'};
    final extra = d.entries.where((e) => !skip.contains(e.key) && '${e.value ?? ''}'.isNotEmpty && e.value is! Map).toList();
    final received = asDate(d[k.orderBy] ?? d['createdAt']);
    final status = '${d['status'] ?? k.fresh}';
    return InfoSheet(
      kicker: k.heading.isEmpty ? k.label : k.heading,
      title: subject.isNotEmpty ? subject : name,
      chips: [if (status.isNotEmpty) status, if (!canWrite) 'View only'],
      facts: [
        if (subject.isNotEmpty) InfoFact(k.collection == 'partners' ? 'Organisation' : 'Name', name),
        InfoFact('Email', _email, wide: true, copy: true),
        InfoFact('Phone', _phone, copy: true),
        for (final e in extra) InfoFact(_label(e.key), _value(e.value)),
        if (received != null) InfoFact('Received', watDateTime(received), wide: true),
      ],
      description: body,
      descriptionLabel: k.collection == 'partners' ? 'Message / proposal' : 'Message',
      actions: [
        if (_email.isNotEmpty)
          InfoAction(
            Icons.mail_outline_rounded,
            'Email',
            () => _open(Uri(scheme: 'mailto', path: _email, queryParameters: {'subject': 'Re: ${subject.isEmpty ? 'Al-Asad Education Foundation' : subject}'})),
          ),
        if (_phone.isNotEmpty) InfoAction(Icons.chat_outlined, 'WhatsApp', () => _open(Uri.parse('https://wa.me/${_waNumber(_phone)}'))),
        if (_phone.isNotEmpty) InfoAction(Icons.call_outlined, 'Call', () => _open(Uri(scheme: 'tel', path: _phone))),
        if (canWrite && k.collection == 'contact_messages' && status != 'Replied') InfoAction(Icons.mark_email_read_outlined, 'Replied', () => _setStatus('Replied'), tone: InfoTone.primary),
        if (canWrite) InfoAction(Icons.delete_outline_rounded, 'Delete', _delete, tone: InfoTone.danger),
      ],
      children: [
        if (k.statuses.isNotEmpty)
          InfoBlock(
            label: canWrite ? 'Status' : 'Status (Super Admins can change it)',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in k.statuses)
                  ChoiceChip(
                    label: Text(s, style: TextStyle(fontSize: 12.5, color: status == s ? Colors.white : Brand.brownDark)),
                    selected: status == s,
                    onSelected: canWrite && !_busy ? (_) => _setStatus(s) : null,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
