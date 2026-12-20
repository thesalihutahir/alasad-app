import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../format.dart';
import '../site.dart';
import '../theme.dart';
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
      await AppScope.of(context).content.api.addComment(widget.parentPath, author: name.length > 60 ? name.substring(0, 60) : name, text: text.length > 2000 ? text.substring(0, 2000) : text);
      _text.clear();
      await _load();
    } catch (_) {
      _msg = 'Could not post your comment. Check your connection and try again.';
    }
    if (mounted) setState(() => _posting = false);
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Brand.lightGray, fontSize: 14),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.chat_bubble_outline_rounded, color: Brand.gold, size: 20),
              const SizedBox(width: 8),
              Text('Discussion', style: agencyStyle(26)),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: _name, decoration: deco('Your Name'), maxLength: 60, buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null),
                const SizedBox(height: 14),
                TextField(controller: _text, decoration: deco('Join the conversation...'), minLines: 3, maxLines: 6),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Brand.brownDark, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13)),
                    onPressed: _posting ? null : _post,
                    icon: _posting ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded, size: 15),
                    label: const Text('POST COMMENT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
                  ),
                ),
                if (_msg != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_msg!, style: const TextStyle(color: Colors.redAccent, fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_comments == null && !_failed)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(color: Brand.gold, strokeWidth: 2)),
            )
          else if (_failed)
            const _Note('Comments are available when you are online.')
          else if (_comments!.isEmpty)
            const _Note('Be the first to share your thoughts.')
          else
            for (final c in _comments!)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFF3F4F6)),
                ),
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
