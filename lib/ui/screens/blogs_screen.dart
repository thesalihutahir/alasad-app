import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../../data/models.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/comments.dart';
import '../widgets/now_playing_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/smart_text.dart';
import 'audios_screen.dart' show languages;
import 'ebooks_screen.dart';
import 'podcasts_screen.dart' show LoadMore;

/// The three blog collections and how their fields differ.
enum BlogKind {
  article(
    'articles',
    'Article',
    'Articles',
    'Reflections on faith, society, and personal growth.',
    Icons.edit_note_rounded,
    Color(0xFF2563EB),
    'assets/images/heroes/blogs-articles-hero.webp',
    '/blogs/articles',
  ),
  news(
    'news',
    'News',
    'News & Updates',
    'Latest happenings, events, and foundation announcements.',
    Icons.newspaper_rounded,
    Color(0xFFEA580C),
    'assets/images/heroes/blogs-updates-hero.webp',
    '/blogs/updates',
  ),
  research(
    'research',
    'Research',
    'Research & Papers',
    'Scholarly publications and academic discourses.',
    Icons.history_edu_rounded,
    Color(0xFF7C3AED),
    'assets/images/heroes/blogs-research-publications-hero.webp',
    '/blogs/research-and-publications',
  );

  const BlogKind(this.collection, this.label, this.title, this.blurb, this.icon, this.color, this.hero, this.path);
  final String collection;
  final String label;
  final String title;
  final String blurb;
  final IconData icon;
  final Color color;
  final String hero;
  final String path;

  static BlogKind fromType(String? t) => switch (t) {
    'news' => BlogKind.news,
    'research' => BlogKind.research,
    _ => BlogKind.article,
  };
}

/// One blog post with the field names normalised across collections.
class Post {
  Post(this.kind, this.doc);
  final BlogKind kind;
  final Doc doc;

  String get id => doc.id;
  String get title => doc.opt('title') ?? doc.opt('headline') ?? doc.s('researchTitle');
  String get excerpt => doc.opt('excerpt') ?? doc.opt('shortDescription') ?? doc.s('abstract');
  String get author => doc.opt('author') ?? doc.opt('authors') ?? 'Admin';
  String? get image => doc.opt('featuredImage');
  String get body => doc.s('body');
  String get language => doc.s('language');
  bool get arabic => language == 'Arabic' || (language.isEmpty && isArabic(title));
  DateTime? get date => kind == BlogKind.news ? (doc.d('eventDate') ?? doc.d('createdAt')) : doc.d('createdAt');
  String get readTime {
    final words = body.trim().isEmpty ? 0 : body.trim().split(RegExp(r'\s+')).length;
    final t = (words / 200).ceil().clamp(1, 999);
    if (language == 'Arabic') return '$t دقائق قراءة';
    if (language == 'Hausa') return 'Minti $t karatu';
    return '$t min read';
  }

  bool get published => doc['status'] == null || doc['status'] == 'Published';
}

List<Post> postsOf(ContentStore c, BlogKind k) {
  final list = [for (final d in c.list(k.collection)) Post(k, d)]..retainWhere((p) => p.published);
  list.sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
  return list;
}

void openPost(BuildContext context, Post p) => push(context, BlogReadScreen(id: p.id, kind: p.kind));

const _cols = ['articles', 'news', 'research'];

// ---------------------------------------------------------------------------
// Hub
// ---------------------------------------------------------------------------

class BlogsScreen extends StatefulWidget {
  const BlogsScreen({super.key});
  @override
  State<BlogsScreen> createState() => _BlogsScreenState();
}

class _BlogsScreenState extends State<BlogsScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(_cols);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final loading = !_cols.every(c.has);
        final all = [for (final k in BlogKind.values) ...postsOf(c, k).take(3)]..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
        return SitePage(
          title: 'Blogs',
          onRefresh: () => c.loadAll(_cols, force: true),
          children: [
            const OfflineNote(),
            const LightHero(image: 'assets/images/heroes/blogs-overview-hero.webp', title: 'Insights & Updates', subtitle: 'Read our latest thoughts, foundation news, and scholarly research.'),
            const SizedBox(height: 20),
            for (final k in BlogKind.values) _KindCard(kind: k, count: c.has(k.collection) ? postsOf(c, k).length : null),
            const SizedBox(height: 28),
            if (loading)
              const SkeletonList(count: 4, wide: true)
            else if (all.isEmpty)
              const EmptyNote('No posts published yet.', icon: Icons.article_outlined)
            else ...[
              const SectionTitle('Latest Featured', divider: false, size: 26),
              const SizedBox(height: 12),
              FeaturedPostCard(post: all.first),
              if (all.length > 1) ...[
                const SizedBox(height: 32),
                const SectionTitle('Recent Posts', size: 24),
                const SizedBox(height: 12),
                for (final p in all.skip(1).take(6)) PostRow(post: p, showKind: true),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({required this.kind, this.count});
  final BlogKind kind;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => push(context, BlogListScreen(kind: kind)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: kind.color.withValues(alpha: 0.1), shape: BoxShape.circle),
                  child: Icon(kind.icon, color: kind.color, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(kind.title, style: agencyStyle(20)),
                      const SizedBox(height: 2),
                      Text(kind.blurb, style: const TextStyle(fontSize: 12, color: Brand.gray, height: 1.35)),
                    ],
                  ),
                ),
                if (count != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      '$count',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.brown),
                    ),
                  ),
                const Icon(Icons.chevron_right_rounded, color: Brand.lightGray),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cards
// ---------------------------------------------------------------------------

class FeaturedPostCard extends StatelessWidget {
  const FeaturedPostCard({super.key, required this.post});
  final Post post;

  @override
  Widget build(BuildContext context) {
    final p = post;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: GestureDetector(
        onTap: () => openPost(context, p),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
            aspectRatio: 4 / 3.4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Img(p.image),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x33000000), Color(0xE6432E16)], stops: [0, 0.4, 1]),
                  ),
                ),
                Positioned(left: 16, top: 16, child: _KindBadge(kind: p.kind, solid: true)),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 18,
                  child: Column(
                    crossAxisAlignment: p.arabic ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                    children: [
                      Text('${shortDate(p.date)}  •  ${p.author}', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5)),
                      const SizedBox(height: 6),
                      SmartText(p.title, maxLines: 3, style: agencyStyle(26, color: Colors.white, height: 1.05)),
                      if (p.excerpt.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        SmartText(p.excerpt, maxLines: 2, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13, height: 1.4)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KindBadge extends StatelessWidget {
  const _KindBadge({required this.kind, this.solid = false});
  final BlogKind kind;
  final bool solid;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: solid ? Brand.gold : kind.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
    child: Text(
      kind.label.toUpperCase(),
      style: TextStyle(color: solid ? Colors.white : kind.color, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1.2),
    ),
  );
}

class PostRow extends StatelessWidget {
  const PostRow({super.key, required this.post, this.showKind = false});
  final Post post;
  final bool showKind;

  @override
  Widget build(BuildContext context) {
    final p = post;
    return InkWell(
      onTap: () => openPost(context, p),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 92,
                height: 92,
                child: p.image == null && p.kind == BlogKind.research
                    ? Container(
                        color: BlogKind.research.color.withValues(alpha: 0.08),
                        child: Icon(Icons.description_outlined, color: BlogKind.research.color, size: 32),
                      )
                    : Img(p.image),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (showKind) ...[_KindBadge(kind: p.kind), const SizedBox(width: 6)],
                      if (p.language.isNotEmpty) Tag(p.language, color: Brand.brown),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SmartText(
                    p.title,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.25),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [shortDate(p.date), if (p.kind != BlogKind.news && p.body.isNotEmpty) p.readTime].where((e) => e.isNotEmpty).join('  •  '),
                    style: const TextStyle(fontSize: 11.5, color: Brand.gray),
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

// ---------------------------------------------------------------------------
// List per kind
// ---------------------------------------------------------------------------

class BlogListScreen extends StatefulWidget {
  const BlogListScreen({super.key, required this.kind});
  final BlogKind kind;
  @override
  State<BlogListScreen> createState() => _BlogListScreenState();
}

class _BlogListScreenState extends State<BlogListScreen> {
  String _q = '';
  String _lang = 'All';
  int _visible = 10;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.load(widget.kind.collection);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    final k = widget.kind;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final q = _q.toLowerCase();
        final all = postsOf(c, k);
        final filtered = all
            .where((p) => (_lang == 'All' || p.language == _lang) && (q.isEmpty || p.title.toLowerCase().contains(q) || p.excerpt.toLowerCase().contains(q) || p.author.toLowerCase().contains(q)))
            .toList();
        final featured = filtered.isEmpty ? null : filtered.first;
        final rest = filtered.skip(1).take(_visible).toList();
        return SitePage(
          title: k.title,
          onRefresh: () => c.load(k.collection, force: true),
          children: [
            const OfflineNote(),
            LightHero(image: k.hero, title: k.title, subtitle: k.blurb),
            const SizedBox(height: 20),
            SearchBox(hint: 'Search ${k.title.toLowerCase()}...', onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 20),
            FilterPills(options: const ['All', ...languages], selected: _lang, onSelected: (v) => setState(() => _lang = v), label: null),
            const SizedBox(height: 24),
            if (!c.has(k.collection))
              const SkeletonList(count: 5)
            else if (featured == null)
              EmptyNote(all.isEmpty ? 'Nothing published yet.' : 'No matches. Try another language or search.', icon: k.icon)
            else ...[
              FeaturedPostCard(post: featured),
              const SizedBox(height: 16),
              for (final p in rest) PostRow(post: p),
              if (rest.length < filtered.length - 1) LoadMore(onTap: () => setState(() => _visible += 10)),
            ],
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Reader
// ---------------------------------------------------------------------------

class BlogReadScreen extends StatefulWidget {
  const BlogReadScreen({super.key, required this.id, this.kind});
  final String id;

  /// Unknown when opened from a link; then every collection is searched.
  final BlogKind? kind;

  @override
  State<BlogReadScreen> createState() => _BlogReadScreenState();
}

class _BlogReadScreenState extends State<BlogReadScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = AppScope.of(context).content;
    widget.kind == null ? c.loadAll(_cols) : c.load(widget.kind!.collection);
  }

  Post? _find(ContentStore c) {
    for (final k in widget.kind == null ? BlogKind.values : [widget.kind!]) {
      final d = c.find(k.collection, widget.id);
      if (d != null) return Post(k, d);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final p = _find(c);
        final loading = p == null && !(widget.kind == null ? _cols.every(c.has) : c.has(widget.kind!.collection));
        if (p == null) {
          return SitePage(
            title: 'Blogs',
            children: [if (loading) const SkeletonPage() else const EmptyNote('This post could not be found.', icon: Icons.article_outlined)],
          );
        }
        final dir = p.arabic ? TextDirection.rtl : TextDirection.ltr;
        final related = p.kind == BlogKind.news ? postsOf(c, BlogKind.news).where((x) => x.id != p.id).take(3).toList() : const <Post>[];
        final webPath = '/blogs/read/${p.id}';
        return SitePage(
          title: p.kind.title,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      p.image == null && p.kind == BlogKind.research
                          ? Container(
                              color: BlogKind.research.color.withValues(alpha: 0.08),
                              child: Icon(Icons.description_outlined, color: BlogKind.research.color, size: 64),
                            )
                          : Img(p.image),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x99000000)]),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        bottom: 14,
                        child: Row(
                          children: [
                            _KindBadge(kind: p.kind, solid: true),
                            for (final t in [p.doc.s('category'), p.language, p.doc.s('researchType')].where((e) => e.isNotEmpty)) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(6)),
                                child: Text(
                                  t.toUpperCase(),
                                  style: const TextStyle(color: Brand.brownDark, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1.2),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Directionality(
              textDirection: dir,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.title,
                      style: p.arabic ? const TextStyle(fontFamily: 'Tajawal', fontSize: 26, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.35) : agencyStyle(32, height: 1.05),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: 56,
                      height: 4,
                      decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(4)),
                    ),
                    const SizedBox(height: 16),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          _Meta(Icons.person_outline_rounded, p.author),
                          _Meta(Icons.calendar_today_outlined, longDate(p.date)),
                          if (p.kind == BlogKind.article && p.body.isNotEmpty) _Meta(Icons.schedule_rounded, p.readTime),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (p.kind != BlogKind.article && p.excerpt.isNotEmpty)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: BorderDirectional(start: BorderSide(color: p.kind == BlogKind.research ? BlogKind.research.color : Brand.gold, width: 4)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (p.kind == BlogKind.research) ...[
                              Text(
                                p.arabic ? 'الملخص' : 'ABSTRACT',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: Brand.brownDark),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Text(
                              p.excerpt,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.6,
                                color: const Color(0xFF4B5563),
                                fontStyle: p.arabic ? FontStyle.normal : FontStyle.italic,
                                fontFamily: p.arabic ? 'Amiri' : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (p.body.isNotEmpty) PostBody(markdown: p.body, arabic: p.arabic),
                    if (p.kind == BlogKind.research) ...[
                      const SizedBox(height: 8),
                      if (p.doc.opt('pdfUrl') != null)
                        _WideButton(
                          icon: Icons.menu_book_rounded,
                          label: p.arabic ? 'اقرأ البحث' : 'Read the paper',
                          filled: true,
                          onTap: () => pushFull(context, ReaderScreen(title: p.title, url: p.doc.s('pdfUrl'), bookId: 'research_${p.id}', author: p.author)),
                        ),
                      if (p.doc.opt('doi') != null) _WideButton(icon: Icons.link_rounded, label: 'DOI link', onTap: () => openExternal(p.doc.s('doi'))),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            LikeShareRow(collection: p.kind.collection, id: p.id, likes: p.doc.n('likes'), title: p.title, webPath: webPath),
            if (related.isNotEmpty) ...[
              const SizedBox(height: 28),
              SectionTitle(p.arabic ? 'أحدث الأخبار' : 'Latest Updates', size: 24),
              const SizedBox(height: 8),
              for (final r in related) PostRow(post: r),
            ],
            const SizedBox(height: 20),
            CommentsSection(parentPath: '${p.kind.collection}/${p.id}'),
          ],
        );
      },
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: Brand.gold),
      const SizedBox(width: 5),
      Text(text, style: const TextStyle(fontSize: 12.5, color: Brand.gray)),
    ],
  );
}

class _WideButton extends StatelessWidget {
  const _WideButton({required this.icon, required this.label, required this.onTap, this.filled = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: SizedBox(
      width: double.infinity,
      height: 52,
      child: filled
          ? FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Brand.brownDark,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: onTap,
              icon: Icon(icon, size: 20),
              label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            )
          : OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Brand.brownDark,
                side: const BorderSide(color: Color(0xFFE5E7EB)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: onTap,
              icon: Icon(icon, size: 18),
              label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
    ),
  );
}

/// Post body: the admin writes Markdown, as on the website.
class PostBody extends StatelessWidget {
  const PostBody({super.key, required this.markdown, required this.arabic});
  final String markdown;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: arabic ? 18 : 15.5, height: arabic ? 1.9 : 1.75, color: const Color(0xFF374151), fontFamily: arabic ? 'Amiri' : 'Lato');
    TextStyle h(double s) => arabic ? TextStyle(fontFamily: 'Tajawal', fontSize: s - 4, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.4) : agencyStyle(s, height: 1.15);
    return MarkdownBody(
      data: markdown,
      selectable: true,
      onTapLink: (_, href, _) {
        if (href != null) openExternal(href);
      },
      styleSheet: MarkdownStyleSheet(
        p: base,
        listBullet: base,
        h1: h(28),
        h2: h(25),
        h3: h(22),
        h4: h(20),
        a: base.copyWith(color: Brand.gold, decoration: TextDecoration.underline),
        strong: base.copyWith(fontWeight: FontWeight.w700, color: Brand.brownDark),
        blockquote: base.copyWith(fontStyle: arabic ? FontStyle.normal : FontStyle.italic, color: Brand.brown),
        blockquoteDecoration: BoxDecoration(
          color: Brand.beige.withValues(alpha: 0.5),
          border: const BorderDirectional(start: BorderSide(color: Brand.gold, width: 4)),
        ),
        blockquotePadding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        pPadding: const EdgeInsets.only(bottom: 6),
        h2Padding: const EdgeInsets.only(top: 14, bottom: 4),
        h3Padding: const EdgeInsets.only(top: 12, bottom: 4),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: Brand.brownDark.withValues(alpha: 0.1))),
        ),
      ),
    );
  }
}
