import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';

import '../../config.dart';
import '../../data/content.dart';
import '../app_scope.dart';
import '../format.dart';
import '../theme.dart';
import 'skeleton.dart';
import 'kit.dart';
import 'smart_text.dart';

/// The website's "Discussion" box: read comments and post one (needs internet).
class CommentsSection extends StatefulWidget {
  const CommentsSection({super.key, required this.parentPath});

  /// e.g. 'audios/abc123'
  final String parentPath;

  @override
  State<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<CommentsSection> {
  final _name = TextEditingController();
  final _text = TextEditingController();
  List<Doc>? _comments;
  bool _failed = false;
  bool _posting = false;
  String? _msg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _name.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await AppScope.of(context).content.api.listChildren(widget.parentPath, 'comments', orderBy: 'createdAtClient');
      if (mounted) setState(() => _comments = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _post() async {
    final name = _name.text.trim();
    final text = _text.text.trim();
    if (name.isEmpty || text.isEmpty) {
      setState(() => _msg = 'Please enter your name and a comment.');
      return;
    }
    setState(() {
      _posting = true;
      _msg = null;
    });
    try {
      final id = await AppScope.of(context).content.api.addComment(widget.parentPath, author: name.length > 60 ? name.substring(0, 60) : name, text: text.length > 2000 ? text.substring(0, 2000) : text);
      _alertAdmins(id);
      _text.clear();
      await _load();
    } catch (_) {
      _msg = 'Could not post your comment. Check your connection and try again.';
    }
    if (mounted) setState(() => _posting = false);
  }

  /// Tells the website a comment was just posted, so admins get a phone alert
  /// (same as the website does). Fire and forget: the comment is already saved.
  void _alertAdmins(String commentId) {
    final parts = widget.parentPath.split('/');
    if (parts.length != 2) return;
    http
        .post(Uri.parse('${AppConfig.siteUrl}/api/comment-alert'),
            headers: const {'Content-Type': 'application/json'}, body: jsonEncode({'parent': parts[0], 'parentId': parts[1], 'commentId': commentId}))
        .timeout(const Duration(seconds: 15))
        .then((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String hint) => InputDecoration(
      hintText: tr(hint),
      hintStyle: const TextStyle(color: Brand.lightGray, fontSize: 14),
      filled: true,
      fillColor: Brand.sand,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Brand.gold.withValues(alpha: 0.4))),
    );
    return Panel(
      title: 'Discussion',
      icon: Icons.chat_bubble_outline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: _name, decoration: deco('Your Name'), maxLength: 60, buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null),
                const SizedBox(height: 10),
                TextField(controller: _text, decoration: deco('Join the conversation...'), minLines: 3, maxLines: 6),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Brand.brownDark, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                    onPressed: _posting ? null : _post,
                    icon: _posting ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded, size: 15),
                    label: const Text('Post comment', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ),
                if (_msg != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_msg!, style: const TextStyle(color: Colors.redAccent, fontSize: 12.5)),
                  ),
              ],
          ),
          const SizedBox(height: 16),
          if (_comments == null && !_failed)
            const Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 2))
          else if (_failed)
            const _Note('Comments are available when you are online.')
          else if (_comments!.isEmpty)
            const _Note('Be the first to share your thoughts.')
          else
            for (final c in _comments!)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: Brand.beige,
                          child: Text(
                            c.s('author').isEmpty ? '?' : c.s('author')[0].toUpperCase(),
                            style: const TextStyle(color: Brand.brownDark, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            c.s('author'),
                            style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark, fontSize: 13.5),
                          ),
                        ),
                        Text(
                          shortDate(c.d('createdAt') ?? (c.n('createdAtClient') > 0 ? DateTime.fromMillisecondsSinceEpoch(c.n('createdAtClient')) : null)),
                          style: const TextStyle(fontSize: 11, color: Brand.lightGray),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SmartText(c.s('text'), style: const TextStyle(fontSize: 14, color: Color(0xFF4B5563), height: 1.5)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE5E7EB)),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Brand.lightGray, fontStyle: FontStyle.italic, fontSize: 13.5),
    ),
  );
}
