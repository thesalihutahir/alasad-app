import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../config.dart';
import '../../ui/theme.dart';
import '../errors.dart';
import 'kit.dart';
import 'scope.dart';

/// Subscribers › Send a newsletter (Super Admins), the same as the web admin's page:
/// write, preview, send yourself a test, send to everyone, and continue a send that stopped.
class NewsletterScreen extends StatefulWidget {
  const NewsletterScreen({super.key});
  @override
  State<NewsletterScreen> createState() => _NewsletterScreenState();
}

class _NewsletterScreenState extends State<NewsletterScreen> {
  static const _max = 6;
  final _subject = TextEditingController();
  final _eyebrow = TextEditingController(text: 'Newsletter');
  final _title = TextEditingController();
  final _intro = TextEditingController();
  final _ctaLabel = TextEditingController(text: 'Visit the media library');
  final _ctaUrl = TextEditingController(text: '/media');
  final List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>>? _history;
  int? _count;
  String _busy = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in [_subject, _eyebrow, _title, _intro, _ctaLabel, _ctaUrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await AdminScope.read(context).api.get('/api/admin/newsletter');
      if (!mounted) return;
      setState(() {
        _history = [for (final x in (r['issues'] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
        _count = (r['subscribers'] as num?)?.toInt() ?? 0;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    }
  }

  Map<String, dynamic> get _issue => {
    'subject': _subject.text.trim(),
    'eyebrow': _eyebrow.text.trim(),
    'title': _title.text.trim(),
    'intro': _intro.text,
    'items': [
      for (final i in _items)
        {
          'kind': i['t'] ?? '',
          'title': i['title'] ?? '',
          'url': i['href'] ?? '',
          'image': i['img'] ?? '',
          'meta': '${i['sub'] ?? ''}'.length > 80 ? '${i['sub']}'.substring(0, 80) : '${i['sub'] ?? ''}',
        },
    ],
    'cta': _ctaUrl.text.trim().isEmpty ? null : {'label': _ctaLabel.text.trim(), 'url': _ctaUrl.text.trim()},
  };

  Future<Map<String, dynamic>?> _run(String action, {Map<String, dynamic> extra = const {}}) async {
    setState(() => _busy = action);
    try {
      return await AdminScope.read(context).api.post('/api/admin/newsletter', {'action': action, 'issue': _issue, ...extra});
    } catch (e) {
      if (mounted) toast(context, plainError(e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  bool _ready() {
    if (_subject.text.trim().isEmpty) {
      toast(context, 'Write a subject line first.');
      return false;
    }
    return true;
  }

  Future<void> _preview() async {
    if (!_ready()) return;
    final r = await _run('preview');
    final html = '${r?['html'] ?? ''}';
    if (html.isEmpty || !mounted) return;
    final web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: (_) => NavigationDecision.prevent))
      ..loadHtmlString(html);
    await showAdminSheet<void>(
      context,
      (c) => SizedBox(
        height: MediaQuery.sizeOf(c).height * 0.82,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(
                'As subscribers will receive it',
                style: TextStyle(fontWeight: FontWeight.w800, color: Brand.brownDark),
              ),
            ),
            Expanded(child: WebViewWidget(controller: web)),
          ],
        ),
      ),
    );
  }

  Future<void> _test() async {
    if (!_ready()) return;
    final r = await _run('test');
    if (r?['ok'] == true && mounted) toast(context, 'A test copy was sent to ${r!['to']}. Check how it looks before sending to everyone.');
  }

  Future<void> _send() async {
    if (!_ready()) return;
    final go = await confirm(
      context,
      title: 'Send to ${_count ?? 'all'} subscribers?',
      message: 'Everyone on the list will receive this email. This cannot be undone. Send yourself a test first if you have not.',
      action: 'Send now',
      danger: true,
    );
    if (!go) return;
    final r = await _run('send');
    if (r == null || !mounted) return;
    await _load();
    if (!mounted) return;
    toast(
      context,
      r['status'] == 'sent' ? 'Newsletter sent to ${r['sentCount']} subscribers.' : '${r['sentCount']} of ${r['total']} sent. ${r['error'] ?? ''} You can continue it from the list below.',
    );
  }

  Future<void> _resume(String id) async {
    setState(() => _busy = 'resume-$id');
    try {
      final r = await AdminScope.read(context).api.post('/api/admin/newsletter', {'action': 'resume', 'id': id});
      await _load();
      if (!mounted) return;
      final done = r['status'] == 'sent';
      toast(context, done ? 'Finished: it has now reached ${r['sentCount']} subscribers.' : 'Still not finished: ${r['sentCount']} of ${r['total']} sent. ${r['error'] ?? ''}');
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _pick() async {
    final picked = await showAdminSheet<Map<String, dynamic>>(context, (c) => _Picker(exclude: {for (final i in _items) '${i['href']}'}));
    if (picked != null && mounted) setState(() => _items.add(picked));
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    if (!data.can('newsletter.send')) {
      return const AdminPage(
        title: 'Send a newsletter',
        children: [EmptyPanel('Only a Super Admin can send newsletters.', icon: Icons.lock_outline_rounded)],
      );
    }
    InputDecoration dec(String label, {String hint = ''}) => InputDecoration(labelText: label, hintText: hint.isEmpty ? null : hint);
    return AdminPage(
      title: 'Send a newsletter',
      padBottom: 40,
      onRefresh: _load,
      children: [
        Text(
          _count == null ? 'Counting subscribers…' : '$_count active subscriber${_count == 1 ? '' : 's'} will receive it. Each email has its own unsubscribe link.',
          style: const TextStyle(fontSize: 13, color: Brand.muted),
        ),
        const SizedBox(height: 12),
        if (_error != null) ErrorPanel(_error!, onRetry: _load),
        FormSection(
          title: 'The email',
          children: [
            TextField(
              controller: _subject,
              maxLength: 120,
              decoration: dec('Subject line', hint: 'e.g. New Tafseer and a new eBook'),
            ),
            TextField(controller: _eyebrow, maxLength: 40, decoration: dec('Small heading')),
            TextField(
              controller: _title,
              maxLength: 140,
              decoration: dec('Title (optional)', hint: 'Same as the subject if empty'),
            ),
            TextField(
              controller: _intro,
              maxLength: 4000,
              minLines: 6,
              maxLines: 14,
              decoration: dec('Message', hint: 'Assalamu alaikum…\n\nLeave an empty line between paragraphs.'),
            ),
          ],
        ),
        FormSection(
          title: 'Featured items (${_items.length}/$_max)',
          note: 'Optional: new lectures, books, articles or programmes. They show as cards with their pictures.',
          children: [
            for (final i in _items)
              Row2(
                dense: true,
                leading: ThumbImage('${i['img'] ?? ''}'.isEmpty ? null : '${i['img']}', size: 44),
                tag: '${i['t'] ?? ''}',
                title: '${i['title'] ?? ''}',
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded, color: Brand.muted),
                  onPressed: () => setState(() => _items.remove(i)),
                ),
              ),
            if (_items.length < _max)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: _pick, icon: const Icon(Icons.add_rounded), label: const Text('Add from the website')),
              ),
          ],
        ),
        FormSection(
          title: 'Button',
          children: [
            TextField(controller: _ctaLabel, maxLength: 40, decoration: dec('Button text')),
            TextField(
              controller: _ctaUrl,
              decoration: dec('Button link', hint: '/media or https://…'),
            ),
          ],
        ),
        GoldButton('Preview', icon: Icons.visibility_outlined, outline: true, busy: _busy == 'preview', onTap: _busy.isEmpty ? _preview : null),
        const SizedBox(height: 10),
        GoldButton('Send me a test', icon: Icons.science_outlined, dark: true, busy: _busy == 'test', onTap: _busy.isEmpty ? _test : null),
        const SizedBox(height: 10),
        GoldButton('Send to ${_count ?? '…'} subscribers', icon: Icons.send_rounded, busy: _busy == 'send', onTap: _busy.isEmpty && (_count ?? 0) > 0 ? _send : null),
        const SizedBox(height: 22),
        const Eyebrow('Sent newsletters'),
        if (_history == null)
          const SkeletonCard(rows: 2)
        else if (_history!.isEmpty)
          const EmptyPanel('Nothing sent yet.', icon: Icons.mail_outline_rounded)
        else
          CardList(
            children: [
              for (final h in _history!)
                Row2(
                  dense: true,
                  title: '${h['subject'] ?? ''}',
                  subtitle: [
                    '${h['sentCount'] ?? 0} of ${h['total'] ?? 0}',
                    _when(h['sentAt'] ?? h['createdAt']),
                    if ('${h['by'] ?? ''}'.isNotEmpty) '${h['by']}',
                    if ('${h['error'] ?? ''}'.isNotEmpty && h['status'] != 'sent') '${h['error']}',
                  ].where((x) => x.isNotEmpty).join(' · '),
                  trailing: ['partial', 'failed', 'sending'].contains(h['status'])
                      ? TextButton(onPressed: _busy.isEmpty ? () => _resume('${h['id']}') : null, child: Text(_busy == 'resume-${h['id']}' ? 'Sending…' : 'Continue'))
                      : StatusPill(_status('${h['status'] ?? ''}')),
                ),
            ],
          ),
      ],
    );
  }

  static String _status(String s) => switch (s) {
    'sent' => 'Sent',
    'partial' => 'Part sent',
    'sending' => 'Sending',
    'failed' => 'Not sent',
    _ => s,
  };

  static String _when(Object? v) {
    DateTime? d;
    if (v is num) d = DateTime.fromMillisecondsSinceEpoch(v.toInt());
    if (v is String) d = DateTime.tryParse(v);
    if (v is Map && v['_seconds'] is num) d = DateTime.fromMillisecondsSinceEpoch((v['_seconds'] as num).toInt() * 1000);
    if (d == null) return '';
    d = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.day}/${d.month}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}

/// Search the website (the same list as the site's search) and pick one item.
class _Picker extends StatefulWidget {
  const _Picker({required this.exclude});
  final Set<String> exclude;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  static List<Map<String, dynamic>>? _cache;
  List<Map<String, dynamic>>? _all = _cache;
  String _q = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_all == null) _fetch();
  }

  Future<void> _fetch() async {
    try {
      final r = await http.get(Uri.parse('${AppConfig.siteUrl}/api/search-index')).timeout(const Duration(seconds: 25));
      final j = jsonDecode(r.body);
      final items = [for (final x in ((j is Map ? j['items'] : null) as List? ?? const [])) (x as Map).cast<String, dynamic>()];
      _cache = items;
      if (mounted) setState(() => _all = items);
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = (_all ?? const <Map<String, dynamic>>[])
        .where((i) => !widget.exclude.contains('${i['href']}') && (q.isEmpty || '${i['title']} ${i['t']} ${i['sub']}'.toLowerCase().contains(q)))
        .take(30)
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search lectures, books, articles…'),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Text(_error!, style: const TextStyle(color: Brand.muted)),
                  )
                : _all == null
                ? const Center(child: CircularProgressIndicator(color: Brand.gold))
                : list.isEmpty
                ? const Center(
                    child: Text('Nothing found.', style: TextStyle(color: Brand.muted)),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final i in list)
                        Row2(
                          dense: true,
                          leading: ThumbImage('${i['img'] ?? ''}'.isEmpty ? null : '${i['img']}', size: 42),
                          tag: '${i['t'] ?? ''}',
                          title: '${i['title'] ?? ''}',
                          onTap: () => Navigator.pop(context, i),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
