import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/theme.dart';
import '../errors.dart';
import '../live.dart';
import 'kit.dart';

/// One Facebook comment. Shown as plain text only, never as a link.
class LiveComment {
  LiveComment(this.id, this.name, this.message, this.at, this.fromPage, this.seen);
  final String id, name, message;
  final DateTime at;
  final bool fromPage;

  /// When this phone first got it, so new ones slide in and fade out.
  final DateTime seen;

  String get shownName => name.trim().isEmpty ? 'Facebook user' : name.trim();
  String get initial => shownName.characters.first.toUpperCase();
}

bool _rtl(String s) => RegExp(r'[\u0600-\u06FF]').hasMatch(s);

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 10) return 'now';
  if (d.inMinutes < 1) return '${d.inSeconds} s ago';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  return '${d.inHours} h ago';
}

/// Viewers and comments of a public Facebook live, for admins only. They are never drawn
/// into the broadcast or the recording. Asks the website every 4 seconds while it runs.
class AudienceFeed extends ChangeNotifier {
  AudienceFeed(this.service);
  final LiveService service;

  final List<LiveComment> comments = [];
  int? viewers;
  bool available = false;
  String note = '';
  String url = '';
  Timer? _timer;
  bool _busy = false;
  bool _closed = false;

  /// Comments that came in while they were hidden.
  int unseen = 0;
  bool hidden = false;

  void start() {
    _timer?.cancel();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void setHidden(bool v) {
    hidden = v;
    if (!v) unseen = 0;
    notifyListeners();
  }

  Future<void> _tick() async {
    if (_busy || _closed) return;
    _busy = true;
    try {
      final r = await service.audience(after: comments.isEmpty ? '' : comments.last.id);
      if (_closed) return;
      if (r == null) {
        available = false;
        note = '';
        stop();
      } else {
        available = r['available'] == true;
        final v = r['viewers'];
        viewers = v is num ? v.toInt() : null;
        note = '${r['note'] ?? ''}';
        if ('${r['url'] ?? ''}'.startsWith('https://')) url = '${r['url']}';
        final now = DateTime.now();
        final known = comments.map((c) => c.id).toSet();
        var added = 0;
        for (final c in (r['comments'] as List? ?? const [])) {
          if (c is! Map) continue;
          final id = '${c['id'] ?? ''}';
          final msg = '${c['message'] ?? ''}'.trim();
          if (id.isEmpty || msg.isEmpty || known.contains(id)) continue;
          final at = c['at'] is num ? DateTime.fromMillisecondsSinceEpoch((c['at'] as num).toInt()) : now;
          comments.add(LiveComment(id, '${c['name'] ?? ''}', msg, at, c['fromPage'] == true, now));
          added++;
        }
        if (comments.length > 300) comments.removeRange(0, comments.length - 300);
        if (hidden) unseen += added;
      }
      notifyListeners();
    } catch (_) {
      // A missed answer is fine: the next one comes in 4 seconds.
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _closed = true;
    stop();
    super.dispose();
  }
}

const _glass = Color(0x9E140F09);
const _gold = Color(0xFFE9C987);

Widget _avatar(LiveComment c, double size) => Container(
  width: size,
  height: size,
  alignment: Alignment.center,
  decoration: BoxDecoration(shape: BoxShape.circle, color: c.fromPage ? Brand.brownDark : const Color(0xFFC29A4A)),
  child: Text(
    c.fromPage ? 'A' : c.initial,
    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.5, height: 1),
  ),
);

/// The newest three comments over the picture: they slide in and fade out after a few seconds.
class CommentStack extends StatefulWidget {
  const CommentStack({super.key, required this.feed, required this.width, this.alignEnd = false, this.onOpen, this.hideButton = false});
  final AudienceFeed feed;
  final double width;
  final bool alignEnd;
  final VoidCallback? onOpen;
  final bool hideButton;
  @override
  State<CommentStack> createState() => _CommentStackState();
}

class _CommentStackState extends State<CommentStack> {
  static const _keep = Duration(seconds: 14);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    widget.feed.addListener(_changed);
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _t?.cancel();
    widget.feed.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.feed;
    final cross = widget.alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    if (f.hidden) {
      return GestureDetector(
        onTap: () => f.setHidden(false),
        child: _pill(Icons.chat_bubble_outline_rounded, 'Comments', badge: f.unseen > 0 ? '${f.unseen > 99 ? '99+' : f.unseen} new' : null),
      );
    }
    final now = DateTime.now();
    final recent = f.comments.where((c) => now.difference(c.seen) < _keep).toList();
    final shown = recent.length > 4 ? recent.sublist(recent.length - 4) : recent;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: cross,
      children: [
        for (var i = 0; i < shown.length; i++)
          TweenAnimationBuilder<double>(
            key: ValueKey(shown[i].id),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) => Opacity(
              opacity: v * (now.difference(shown[i].seen) > _keep - const Duration(seconds: 2) ? 0.0 : [0.45, 0.7, 0.9, 1.0][4 - shown.length + i]),
              child: Transform.translate(offset: Offset(0, (1 - v) * 16), child: child),
            ),
            child: GestureDetector(onTap: widget.onOpen, child: _bubble(shown[i])),
          ),
        if (widget.hideButton && shown.isNotEmpty) ...[const SizedBox(height: 8), GestureDetector(onTap: () => f.setHidden(true), child: _pill(Icons.speaker_notes_off_outlined, 'Hide comments'))],
      ],
    );
  }

  Widget _pill(IconData icon, String label, {String? badge}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(30)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 14),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        if (badge != null) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: const Color(0xFFD7372B), borderRadius: BorderRadius.circular(9)),
            child: Text(
              badge,
              style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _bubble(LiveComment c) {
    final rtl = _rtl(c.message) || _rtl(c.shownName);
    const shadow = [Shadow(color: Color(0x80000000), blurRadius: 2, offset: Offset(0, 1))];
    return Container(
      constraints: BoxConstraints(maxWidth: widget.width),
      margin: const EdgeInsets.only(top: 5),
      padding: const EdgeInsets.fromLTRB(4, 4, 9, 5),
      decoration: BoxDecoration(color: const Color(0x6B140F09), borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        children: [
          Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0xB3FFFFFF), spreadRadius: 1.5)],
            ),
            child: _avatar(c, 20),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: c.shownName,
                    style: const TextStyle(color: _gold, fontWeight: FontWeight.w900),
                  ),
                  const TextSpan(text: '  '),
                  TextSpan(text: c.message),
                ],
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.32, shadows: shadow),
            ),
          ),
        ],
      ),
    );
  }
}

/// Viewers next to the live time.
class ViewerCount extends StatelessWidget {
  const ViewerCount({super.key, required this.feed, this.pill = true, this.column = false});
  final AudienceFeed feed;
  final bool pill;

  /// Landscape: the eye above the number, like the other figures in the left column.
  final bool column;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (context, _) {
      final v = feed.viewers;
      if (v == null) return const SizedBox.shrink();
      if (column) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.visibility_outlined, color: Colors.white, size: 17),
            Text(
              '$v',
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1.2),
            ),
          ],
        );
      }
      final row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.visibility_outlined, color: Colors.white, size: 14),
          const SizedBox(width: 4),
          Text(
            '$v',
            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ],
      );
      if (!pill) return row;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(30)),
        child: row,
      );
    },
  );
}

/// One comment as a row on a light background (the full list and Live control).
class CommentRow extends StatelessWidget {
  const CommentRow(this.c, {super.key, this.feed});
  final LiveComment c;

  /// Given: a Reply button under the comment (answers as the Facebook Page).
  final AudienceFeed? feed;
  @override
  Widget build(BuildContext context) {
    final rtl = _rtl(c.message) || _rtl(c.shownName);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        children: [
          _avatar(c, 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: rtl ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: c.shownName,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Brand.brownDark),
                      ),
                      TextSpan(
                        text: '\u2068 · ${_ago(c.at)}\u2069',
                        style: const TextStyle(fontSize: 11.5, color: Brand.muted),
                      ),
                    ],
                  ),
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                ),
                const SizedBox(height: 2),
                Text(
                  c.message,
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                  style: const TextStyle(fontSize: 13.5, height: 1.35, color: Brand.brownDark),
                ),
                if (feed != null && !c.fromPage)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => replyToComment(context, feed!, c),
                    child: const Padding(
                      padding: EdgeInsets.only(top: 4, bottom: 2),
                      child: Text(
                        'Reply',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Brand.gold),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Answers [c] on Facebook as the Page. Shows what is being answered and asks before posting.
Future<void> replyToComment(BuildContext context, AudienceFeed feed, LiveComment c) async {
  final ctrl = TextEditingController();
  var busy = false;
  await showDialog<void>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        backgroundColor: Brand.sand,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Reply to ${c.shownName}',
          style: const TextStyle(fontFamily: 'Agency', fontSize: 22, color: Brand.brownDark),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '"${c.message}"',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Brand.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              maxLength: 500,
              decoration: const InputDecoration(filled: true, fillColor: Colors.white, hintText: 'Your reply'),
            ),
            const Text('Posted publicly on Facebook as the foundation\'s Page.', style: TextStyle(fontSize: 12, color: Brand.muted)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(d),
            child: const Text('Cancel', style: TextStyle(color: Brand.muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder()),
            onPressed: busy
                ? null
                : () async {
                    final text = ctrl.text.trim();
                    if (text.isEmpty) return;
                    set(() => busy = true);
                    try {
                      await feed.service.replyToComment(c.id, text);
                      if (d.mounted) Navigator.pop(d);
                      if (context.mounted) toast(context, 'Reply posted.');
                    } catch (e) {
                      set(() => busy = false);
                      if (context.mounted) toast(context, plainError(e));
                    }
                  },
            child: const Text('Post reply'),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
}

/// Every comment of this live, newest first.
Future<void> showCommentsSheet(BuildContext context, AudienceFeed feed) => showAdminSheet<void>(
  context,
  (c) => SizedBox(
    height: MediaQuery.sizeOf(c).height * 0.66,
    child: ListenableBuilder(
      listenable: feed,
      builder: (c, _) {
        final list = feed.comments.reversed.toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Comments',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Brand.brownDark),
                    ),
                  ),
                  if (feed.viewers != null) ...[
                    const Icon(Icons.visibility_outlined, size: 15, color: Brand.muted),
                    const SizedBox(width: 4),
                    Text(
                      '${feed.viewers} watching',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.muted),
                    ),
                  ],
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 4, 18, 6),
              child: Text('From Facebook. Only admins see them here; they are never shown in the broadcast.', style: TextStyle(fontSize: 12, color: Brand.muted)),
            ),
            if (feed.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
                child: Text(plainError(feed.note), style: const TextStyle(fontSize: 12.5, color: Brand.brown)),
              ),
            Expanded(
              child: list.isEmpty
                  ? const Center(
                      child: Text('No comments yet.', style: TextStyle(color: Brand.muted)),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: Brand.line),
                      itemBuilder: (_, i) => CommentRow(list[i], feed: feed),
                    ),
            ),
            if (feed.url.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse(feed.url), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Open the live on Facebook'),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  ),
);

/// Live control: viewers and the latest comments, above the controls.
class AudienceCard extends StatelessWidget {
  const AudienceCard({super.key, required this.feed});
  final AudienceFeed feed;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (context, _) {
      if (!feed.available && feed.note.isEmpty) return const SizedBox.shrink();
      final latest = feed.comments.reversed.take(4).toList();
      return FormSection(
        title: 'Audience',
        note: 'From Facebook, every few seconds. Only admins see this.',
        children: [
          if (feed.viewers != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${feed.viewers}',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Brand.brownDark),
                  ),
                  const Text('watching now on Facebook', style: TextStyle(fontSize: 12, color: Brand.muted)),
                ],
              ),
            ),
          if (feed.note.isNotEmpty) Text(plainError(feed.note), style: const TextStyle(fontSize: 12.5, color: Brand.brown)),
          if (latest.isNotEmpty) ...[
            const SizedBox(height: 4),
            const Text(
              'Latest comments',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Brand.brownDark),
            ),
            for (final c in latest) ...[const Divider(height: 1, color: Brand.line), CommentRow(c, feed: feed)],
            Center(
              child: TextButton(onPressed: () => showCommentsSheet(context, feed), child: const Text('See all comments')),
            ),
          ],
        ],
      );
    },
  );
}
