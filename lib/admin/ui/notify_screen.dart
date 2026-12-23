import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../../ui/widgets/lion.dart' show LionPainter;
import '../data.dart';
import '../schema.dart';
import 'kit.dart';
import 'scope.dart';
import '../errors.dart';

/// Topics the public app subscribes to (same list as the website's lib/push/message.js).
const pushTopics = {
  'all': 'Everyone',
  'audios': 'Audio listeners',
  'videos': 'Video viewers',
  'podcasts': 'Podcast listeners',
  'ebooks': 'eBook readers',
  'blogs': 'Blog readers',
  'programs': 'Programs followers',
  'events': 'Events followers',
};
const pushLimits = (title: 65, body: 240);

String _titleOfDoc(Map<String, dynamic> d) => '${d['title'] ?? d['headline'] ?? d['researchTitle'] ?? 'Untitled'}';
String _bodyOfDoc(Map<String, dynamic> d) {
  final s = '${d['excerpt'] ?? d['shortDescription'] ?? d['abstract'] ?? d['description'] ?? d['speaker'] ?? d['series'] ?? d['author'] ?? ''}';
  return s.length > 200 ? s.substring(0, 200) : s;
}

String _imageOfDoc(Map<String, dynamic> d) {
  final vid = '${d['videoId'] ?? ''}';
  for (final u in [d['coverUrl'], d['coverImage'], d['featuredImage'], d['thumbnail'], d['cover'], if (vid.isNotEmpty) 'https://img.youtube.com/vi/$vid/hqdefault.jpg']) {
    if (u is String && u.startsWith('https://')) return u;
  }
  return '';
}

/// How a new item becomes a notification (same as the website's App Notifications page).
class PushPreset {
  const PushPreset(this.collection, this.topic, this.prefix, this.path, {this.order = 'createdAt'});
  final String collection;
  final String topic;
  final String prefix;
  final String Function(Map<String, dynamic> d) path;
  final String order;

  Map<String, dynamic> message(Map<String, dynamic> d, [CollectionDef? def]) {
    var title = '$prefix: ${_titleOfDoc(d)}';
    if (title.length > pushLimits.title) title = title.substring(0, pushLimits.title);
    return {'topic': topic, 'title': title, 'body': _bodyOfDoc(d), 'image': _imageOfDoc(d), 'path': path(d)};
  }
}

final pushPresets = [
  // Owner (22 Dec): every notification goes to everyone with the app.
  PushPreset('audios', 'all', 'New audio', (d) => '/media/audios/play/${d['id']}', order: 'date'),
  PushPreset('videos', 'all', 'New video', (d) => '/media/videos/${d['id']}', order: 'date'),
  PushPreset('podcasts', 'all', 'New episode', (d) => '/media/podcasts/play/${d['id']}', order: 'date'),
  PushPreset('ebooks', 'all', 'New eBook', (d) => '/media/ebooks/read/${d['id']}'),
  PushPreset('articles', 'all', 'New article', (d) => '/blogs/read/${d['id']}?type=article'),
  PushPreset('news', 'all', 'News', (d) => '/blogs/read/${d['id']}?type=news'),
  PushPreset('research', 'all', 'New research', (d) => '/blogs/read/${d['id']}?type=research'),
  PushPreset('programs', 'all', 'Program', (d) => '/programs/${d['id']}'),
  PushPreset('events', 'all', 'Event', (_) => '/events', order: 'date'),
  PushPreset('audio_series', 'all', 'New series', (d) => '/media/audios/series/${d['id']}'),
  PushPreset('video_playlists', 'all', 'New playlist', (d) => '/media/videos/playlists/${d['id']}'),
  PushPreset('podcast_shows', 'all', 'New show', (d) => '/media/podcasts/shows/${d['id']}'),
  PushPreset('ebook_collections', 'all', 'New collection', (d) => '/media/ebooks/collections/${d['id']}'),
  PushPreset('gallery_albums', 'all', 'New album', (d) => '/media/gallery/albums/${d['id']}'),
  PushPreset('gallery_photos', 'all', 'New photos', (_) => '/media/gallery'),
];

PushPreset? pushPresetFor(String collection) => pushPresets.where((p) => p.collection == collection).firstOrNull;

/// Recently published items that can be announced (newest first).
Future<List<(PushPreset, Map<String, dynamic>, DateTime)>> recentForPush(AdminData data, {int max = 15}) async {
  final out = <(PushPreset, Map<String, dynamic>, DateTime)>[];
  await Future.wait([
    for (final p in pushPresets)
      data
          .list(p.collection, orderBy: collections[p.collection]?.orderBy ?? 'createdAt')
          .then((rows) {
            for (final d in rows.where((d) => !['Draft', 'Scheduled', 'Archived'].contains(d['status'])).take(4)) {
              out.add((p, d, asDate(d['createdAt']) ?? asDate(d['date']) ?? DateTime(2000)));
            }
          })
          .catchError((_) {}),
  ]);
  out.sort((a, b) => b.$3.compareTo(a.$3));
  return out.take(max).toList();
}

class NotifyScreen extends StatefulWidget {
  const NotifyScreen({super.key, this.preset, this.item});

  /// Opens with the message filled in for this item (from its details sheet).
  final PushPreset? preset;
  final Map<String, dynamic>? item;
  @override
  State<NotifyScreen> createState() => _NotifyScreenState();
}

class _NotifyScreenState extends State<NotifyScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _imageC = TextEditingController();
  final _pathC = TextEditingController(text: '/');
  bool _sending = false;
  List<(PushPreset, Map<String, dynamic>, DateTime)>? _recent;
  List<Map<String, dynamic>>? _sent;
  Map<String, dynamic>? _picked;
  String _pickedCollection = '';
  String _pickedPath = '';

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _body, _imageC, _pathC]) {
      c.addListener(() => setState(() {}));
    }
    if (widget.preset != null && widget.item != null) _apply(widget.preset!, widget.item!);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadLists());
  }

  Future<void> _loadLists() async {
    final data = AdminScope.read(context);
    recentForPush(data, max: 10).then((r) {
      if (mounted) setState(() => _recent = r);
    });
    try {
      final r = await data.api.get('/api/admin/push');
      if (mounted) setState(() => _sent = [for (final x in (r['pushes'] as List? ?? const [])) (x as Map).cast<String, dynamic>()]);
    } catch (_) {
      if (mounted) setState(() => _sent = const []);
    }
  }

  void _apply(PushPreset preset, Map<String, dynamic> d) {
    final m = preset.message(d);
    {
      _title.text = m['title'] as String;
      _body.text = m['body'] as String;
      _imageC.text = m['image'] as String;
      _pathC.text = m['path'] as String;
      _picked = d;
      _pickedCollection = preset.collection;
      _pickedPath = m['path'] as String;
    }
  }

  Future<void> _send() async {
    final data = AdminScope.read(context);
    if (_title.text.trim().isEmpty) {
      toast(context, 'Add a title for the notification.');
      return;
    }
    final ok = await confirm(
      context,
      title: 'Send this notification?',
      message: '"${_title.text.trim()}" goes to everyone with the Al-Asad app straight away. It cannot be recalled.',
      action: 'Send now',
    );
    if (!ok) return;
    setState(() => _sending = true);
    try {
      final path = _pathC.text.trim().isEmpty ? '/' : _pathC.text.trim();
      if (!path.startsWith('/')) throw 'The page must start with /, for example /events.';
      final msg = {'title': _title.text.trim(), 'body': _body.text.trim(), 'image': _imageC.text.trim()};
      // A published item: the website works out its page and remembers when it was announced.
      final item = _picked != null && path == _pickedPath && '${_picked!['id'] ?? ''}'.isNotEmpty;
      await data.api.post(
        '/api/admin/push',
        item
            ? {
                ...msg,
                'item': {'collection': _pickedCollection, 'id': '${_picked!['id']}'},
              }
            : {...msg, 'path': path},
      );
      if (!mounted) return;
      toast(context, 'Notification sent.');
      setState(() {
        _title.clear();
        _body.clear();
        _imageC.clear();
        _pathC.text = '/';
        _picked = null;
      });
      _loadLists();
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    if (!data.can('push.send')) {
      return const AdminPage(
        title: 'App notification',
        children: [EmptyPanel('You do not have permission to send app notifications.', icon: Icons.lock_outline_rounded)],
      );
    }
    final recent = _recent;
    final sent = _sent;
    return AdminPage(
      title: 'App notifications',
      padBottom: 30,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: Text(
            'Send a notification to everyone who uses the Al-Asad app. Pick something you published, or write an announcement.',
            style: TextStyle(fontSize: 13.5, color: Brand.muted, height: 1.45),
          ),
        ),
        FormSection(
          title: 'Announce something new',
          icon: Icons.auto_awesome_outlined,
          note: 'Tap one to fill in the message below.',
          children: [
            SizedBox(
              height: 74,
              child: recent == null
                  ? const Center(
                      child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Brand.gold)),
                    )
                  : recent.isEmpty
                  ? const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Nothing published yet.', style: TextStyle(color: Brand.muted)),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: recent.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final (p, d, _) = recent[i];
                        final on = identical(_picked, d);
                        return GestureDetector(
                          onTap: () => setState(() => _apply(p, d)),
                          child: Container(
                            width: 236,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: on ? const Color(0xFFFDF3E4) : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: on ? Brand.gold : Brand.line, width: on ? 1.5 : 1),
                            ),
                            child: Row(
                              children: [
                                ThumbImage(_imageOfDoc(d), size: 56, icon: collections[p.collection]?.icon ?? Icons.image_outlined),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        (collections[p.collection]?.label ?? p.prefix).toUpperCase(),
                                        style: const TextStyle(fontSize: 10, color: Brand.gold, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                                      ),
                                      Text(
                                        _titleOfDoc(d),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.25),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
        FormSection(
          title: 'Message',
          icon: Icons.notifications_active_outlined,
          children: [
            _input('Title', _title, pushLimits.title, required: true),
            const SizedBox(height: 14),
            _input('Message', _body, pushLimits.body, lines: 3, optional: true),
            const SizedBox(height: 14),
            _input('Picture link', _imageC, 0, optional: true, hint: 'https://...', url: true),
            const SizedBox(height: 14),
            _input('Opens this page', _pathC, 0, hint: '/events', url: true, icon: Icons.link_rounded),
            const SizedBox(height: 6),
            const Text('A page of the website, such as /media/audios or /events.', style: TextStyle(fontSize: 11.5, color: Brand.muted)),
            const SizedBox(height: 16),
            GoldButton('Send notification', icon: Icons.send_rounded, busy: _sending, onTap: _send),
          ],
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.phone_android_rounded, size: 18, color: Brand.gold),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'On their phone',
                    style: TextStyle(fontFamily: 'Agency', fontSize: 21, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle),
                      child: CustomPaint(
                        painter: LionPainter(draw: 1, fill: 1, fillColor: Colors.white, strokeColor: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Al-Asad · now', style: TextStyle(fontSize: 10.5, color: Brand.muted)),
                          const SizedBox(height: 2),
                          Text(
                            _title.text.isEmpty ? 'The title appears here' : _title.text,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: Brand.brownDark),
                          ),
                          if (_body.text.isNotEmpty)
                            Text(
                              _body.text,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, color: Brand.brown),
                            ),
                        ],
                      ),
                    ),
                    if (_imageC.text.trim().startsWith('https://')) ...[const SizedBox(width: 8), ThumbImage(_imageC.text.trim(), size: 44)],
                  ],
                ),
              ),
            ],
          ),
        ),
        FormSection(
          title: 'Sent recently',
          icon: Icons.history_rounded,
          children: [
            if (sent == null)
              const SkeletonCard(rows: 2)
            else if (sent.isEmpty)
              const Text('No notifications sent yet.', style: TextStyle(fontSize: 13.5, color: Brand.muted))
            else ...[
              for (final r in sent.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      ThumbImage('${r['image'] ?? ''}', size: 40, icon: Icons.notifications_none_rounded),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r['title'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                            ),
                            Text([r['by'], ago(asDate(r['sentAt']))].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '), style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              if (sent.length > 5)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => push(context, const _PushHistory()),
                    child: const Text(
                      'See all',
                      style: TextStyle(color: Brand.gold, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _input(String label, TextEditingController c, int max, {int lines = 1, bool required = false, bool optional = false, String? hint, bool url = false, IconData? icon}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text.rich(
        TextSpan(
          children: [
            TextSpan(text: label),
            if (optional)
              const TextSpan(
                text: ' (optional)',
                style: TextStyle(fontWeight: FontWeight.w400, color: Brand.muted),
              ),
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: Color(0xFFC0392B)),
              ),
          ],
        ),
        style: const TextStyle(fontSize: 13.5, color: Brand.brownDark, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 7),
      Container(
        padding: EdgeInsets.fromLTRB(14, 12, 14, max > 0 ? 4 : 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Brand.line),
        ),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 18, color: Brand.gold), const SizedBox(width: 10)],
            Expanded(
              child: TextField(
                controller: c,
                maxLength: max > 0 ? max : null,
                minLines: lines,
                maxLines: lines == 1 ? 1 : 5,
                keyboardType: url ? TextInputType.url : null,
                textCapitalization: url ? TextCapitalization.none : TextCapitalization.sentences,
                style: const TextStyle(fontSize: 15, color: Brand.brownDark),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: hint,
                  hintStyle: const TextStyle(color: Color(0xFFBCAE9A)),
                  counterStyle: const TextStyle(fontSize: 10.5, color: Brand.muted),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _PushHistory extends StatefulWidget {
  const _PushHistory();
  @override
  State<_PushHistory> createState() => _PushHistoryState();
}

class _PushHistoryState extends State<_PushHistory> {
  List<Map<String, dynamic>>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final r = await AdminScope.read(context).api.get('/api/admin/push');
      setState(() => _rows = [for (final x in (r['pushes'] as List? ?? const [])) (x as Map).cast<String, dynamic>()]);
    } catch (e) {
      setState(() => _error = plainError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return AdminPage(
      title: 'Sent notifications',
      onRefresh: _load,
      children: [
        if (_error != null)
          ErrorPanel(_error!, onRetry: _load)
        else if (rows == null)
          const SkeletonCard(rows: 5)
        else if (rows.isEmpty)
          const EmptyPanel('No notifications sent yet.', icon: Icons.notifications_none_rounded)
        else
          CardList(
            spaced: true,
            children: [
              for (final r in rows)
                Row2(
                  leading: ThumbImage('${r['image'] ?? ''}', size: 44, icon: Icons.notifications_none_rounded),
                  title: '${r['title'] ?? ''}',
                  subtitle: [pushTopics[r['topic']] ?? r['topic'], r['by'], ago(asDate(r['sentAt']))].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
                ),
            ],
          ),
      ],
    );
  }
}
