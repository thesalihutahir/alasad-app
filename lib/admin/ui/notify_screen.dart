import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../data.dart';
import '../schema.dart';
import 'kit.dart';
import 'scope.dart';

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
  String _image = '';
  String _path = '/';
  String _opens = 'Home page';
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
    _body.addListener(() => setState(() {}));
    if (widget.preset != null && widget.item != null) _apply(widget.preset!, widget.item!);
  }

  Future<void> _pickContent() async {
    final data = AdminScope.read(context);
    final picked = await showModalBottomSheet<(PushPreset, Map<String, dynamic>)>(
      context: context,
      backgroundColor: Brand.sand,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => _RecentPicker(data: data),
    );
    if (picked == null) return;
    final (preset, d) = picked;
    setState(() => _apply(preset, d));
  }

  void _apply(PushPreset preset, Map<String, dynamic> d) {
    final m = preset.message(d);
    {
      _title.text = m['title'] as String;
      _body.text = m['body'] as String;
      _image = m['image'] as String;
      _path = m['path'] as String;
      _opens = '${collections[preset.collection]?.label ?? preset.prefix} · ${_titleOfDoc(d)}';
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
      await data.api.post('/api/admin/push', {'topic': 'all', 'title': _title.text.trim(), 'body': _body.text.trim(), 'image': _image, 'path': _path});
      if (!mounted) return;
      toast(context, 'Notification sent.');
      setState(() {
        _title.clear();
        _body.clear();
        _image = '';
        _path = '/';
        _opens = 'Home page';
      });
    } catch (e) {
      if (mounted) toast(context, '$e');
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
    return AdminPage(
      title: 'App notification',
      padBottom: 30,
      actions: [RoundButton(icon: Icons.history_rounded, tooltip: 'Sent notifications', onTap: () => push(context, const _PushHistory()))],
      bottom: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: GoldButton('Send now', icon: Icons.send_rounded, busy: _sending, onTap: _send),
        ),
      ),
      children: [
        const Eyebrow('Preview on phone'),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFF2B1D0D), borderRadius: BorderRadius.circular(22)),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: Brand.sand.withValues(alpha: 0.96), borderRadius: BorderRadius.circular(16)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/images/icon.png', width: 30, height: 30)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Al-Asad Platform · now', style: TextStyle(fontSize: 11, color: Brand.muted)),
                      const SizedBox(height: 2),
                      Text(
                        _title.text.isEmpty ? 'Notification title' : _title.text,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: Brand.brownDark),
                      ),
                      if (_body.text.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          _body.text,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: Brand.brown),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_image.isNotEmpty) ...[const SizedBox(width: 8), ThumbImage(_image, size: 44)],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: _pickContent,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Brand.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'OPENS',
                        style: TextStyle(fontSize: 11, color: Brand.muted, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _opens,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, color: Brand.brownDark),
                      ),
                      const Text('Tap to fill from recent content', style: TextStyle(fontSize: 11.5, color: Brand.gold)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Color(0xFFC9BBA6)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _input('Title', _title, pushLimits.title),
        const SizedBox(height: 10),
        _input('Message', _body, pushLimits.body, lines: 3),
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(Icons.groups_2_outlined, size: 18, color: Brand.gold),
            const SizedBox(width: 8),
            Text(
              'Goes to everyone with the Al-Asad app',
              style: TextStyle(fontSize: 12.5, color: Brand.brownDark.withValues(alpha: 0.8), fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text('Every notification is recorded in the Activity log.', style: TextStyle(fontSize: 11.5, color: Brand.muted)),
      ],
    );
  }

  Widget _input(String label, TextEditingController c, int max, {int lines = 1}) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Brand.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(fontSize: 11, color: Brand.muted, fontWeight: FontWeight.w700, letterSpacing: 0.4),
        ),
        TextField(
          controller: c,
          maxLength: max,
          minLines: lines,
          maxLines: lines == 1 ? 1 : 5,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 15, color: Brand.brownDark),
          decoration: const InputDecoration(
            isDense: true,
            border: InputBorder.none,
            counterStyle: TextStyle(fontSize: 10.5, color: Brand.muted),
          ),
        ),
      ],
    ),
  );
}

class _RecentPicker extends StatefulWidget {
  const _RecentPicker({required this.data});
  final AdminData data;
  @override
  State<_RecentPicker> createState() => _RecentPickerState();
}

class _RecentPickerState extends State<_RecentPicker> {
  List<(PushPreset, Map<String, dynamic>, DateTime)>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final out = <(PushPreset, Map<String, dynamic>, DateTime)>[];
    await Future.wait([
      for (final p in pushPresets)
        widget.data
            .list(p.collection, orderBy: collections[p.collection]?.orderBy ?? 'createdAt')
            .then((rows) {
              for (final d in rows.where((d) => !['Draft', 'Scheduled', 'Archived'].contains(d['status'])).take(4)) {
                out.add((p, d, asDate(d['createdAt']) ?? asDate(d['date']) ?? DateTime(2000)));
              }
            })
            .catchError((_) {}),
    ]);
    out.sort((a, b) => b.$3.compareTo(a.$3));
    if (mounted) setState(() => _rows = out.take(15).toList());
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(2)),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Recent content',
                style: TextStyle(fontFamily: 'Agency', fontSize: 24, color: Brand.brownDark),
              ),
            ),
            Flexible(
              child: rows == null
                  ? const Padding(padding: EdgeInsets.all(16), child: SkeletonCard(rows: 4))
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      children: [
                        CardList(
                          children: [
                            Row2(leading: const IconBubble(Icons.home_outlined), title: 'Home page (announcement)', onTap: () => Navigator.pop(context)),
                            for (final r in rows)
                              Row2(
                                leading: ThumbImage(_imageOfDoc(r.$2), size: 44, icon: collections[r.$1.collection]?.icon ?? Icons.image_outlined),
                                title: _titleOfDoc(r.$2),
                                subtitle: '${collections[r.$1.collection]?.label ?? ''} · ${ago(r.$3)}',
                                onTap: () => Navigator.pop(context, (r.$1, r.$2)),
                              ),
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
      setState(() => _error = '$e');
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
