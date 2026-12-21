import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/content.dart';
import '../../data/models.dart';
import '../../services/downloads.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/comments.dart';
import '../widgets/download_button.dart';
import '../widgets/now_playing_card.dart';
import '../widgets/smart_text.dart';
import 'audios_screen.dart' show languages, CollectionHeader;
import 'podcasts_screen.dart' show LoadMore;

const foundation = 'Al-Asad Education Foundation';

String ebookKey(String id) => Downloads.key(SavedKind.ebook, id);

/// A book cover card: 2:3 cover, language badge, title, author, format.
class BookCard extends StatelessWidget {
  const BookCard({super.key, required this.book});
  final Doc book;

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => push(context, EbookScreen(id: book.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 6))],
                  ),
                  child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Img(book.opt('coverUrl'))),
                ),
                if (book.s('language').isNotEmpty)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(5)),
                      child: Text(
                        book.s('language').toUpperCase(),
                        style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: Brand.brownDark, letterSpacing: 0.8),
                      ),
                    ),
                  ),
                if (book.s('access') == 'Members Only')
                  const Positioned(
                    top: 8,
                    right: 8,
                    child: Icon(Icons.lock_rounded, size: 16, color: Colors.white, shadows: [Shadow(blurRadius: 6)]),
                  ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: ListenableBuilder(
                    listenable: downloads,
                    builder: (context, _) => downloads.stateOf(ebookKey(book.id)) == DownloadState.done
                        ? Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle),
                            child: const Icon(Icons.download_done_rounded, size: 14, color: Colors.white),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SmartText(
            book.s('title'),
            maxLines: 2,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: Brand.brownDark, height: 1.3),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(
                child: Text(
                  book.s('author').isEmpty ? '' : 'by ${book.s('author')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: Brand.gray),
                ),
              ),
              Text(
                (book.s('fileFormat').isEmpty ? 'PDF' : book.s('fileFormat')).toUpperCase(),
                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Brand.gold),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class BookGrid extends StatelessWidget {
  const BookGrid({super.key, required this.books});
  final List<Doc> books;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - 18) / 2;
        return Wrap(
          spacing: 18,
          runSpacing: 26,
          children: [
            for (final b in books)
              SizedBox(
                width: w,
                child: BookCard(book: b),
              ),
          ],
        );
      },
    ),
  );
}

class EbooksScreen extends StatefulWidget {
  const EbooksScreen({super.key});
  @override
  State<EbooksScreen> createState() => _EbooksScreenState();
}

class _EbooksScreenState extends State<EbooksScreen> {
  String _lang = 'English';
  String _access = 'All Access';
  String _publisher = 'All Publishers';
  int _visible = 10;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['ebooks', 'ebook_collections']);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final all = c.list('ebooks');
        final books = all.where((b) {
          if (b.s('language') != _lang) return false;
          if (_access == 'Free Books' && b.s('access') != 'Free') return false;
          if (_access == 'Members Only' && b.s('access') != 'Members Only') return false;
          if (_publisher == 'Al-Asad Foundation' && b.s('publisher') != foundation) return false;
          if (_publisher == 'External' && b.s('publisher') == foundation) return false;
          return true;
        }).toList();
        final cols = c.list('ebook_collections').where((x) => x.s('category') == _lang).toList();
        final shown = books.take(_visible).toList();
        return SitePage(
          background: Brand.sand,
          onRefresh: () => c.loadAll(['ebooks', 'ebook_collections'], force: true),
          children: [
            const OfflineNote(),
            const LightHero(
              image: 'assets/images/heroes/media-ebooks-hero.webp',
              title: 'eBooks & Publications',
              subtitle: 'Read and download scholarly articles, books, and pamphlets. Build your digital Islamic library today.',
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(color: const Color(0xFFF3F4F6)),
                ),
                child: Row(
                  children: [
                    for (final l in languages)
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _lang = l;
                            _visible = 10;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(color: l == _lang ? Brand.brownDark : Colors.transparent, borderRadius: BorderRadius.circular(40)),
                            alignment: Alignment.center,
                            child: Text(
                              l,
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: l == _lang ? Colors.white : Brand.gray),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (cols.isNotEmpty) ...[
              const SizedBox(height: 40),
              const SectionTitle('Featured Collections', divider: false),
              const SizedBox(height: 8),
              CoverRow(
                items: [
                  for (final x in cols)
                    (
                      title: x.s('title'),
                      image: x.opt('cover'),
                      count: all.where((b) => b.s('collection') == x.s('title')).length,
                      icon: Icons.collections_bookmark_outlined,
                      onTap: () => push(context, EbookCollectionScreen(id: x.id)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 36),
            FilterPills(options: const ['All Access', 'Free Books', 'Members Only'], selected: _access, onSelected: (v) => setState(() => _access = v), label: 'Access'),
            const SizedBox(height: 18),
            FilterPills(options: const ['All Publishers', 'Al-Asad Foundation', 'External'], selected: _publisher, onSelected: (v) => setState(() => _publisher = v), label: 'Publisher'),
            const SizedBox(height: 36),
            SectionTitle('$_lang Books', divider: false),
            const SizedBox(height: 20),
            if (!c.has('ebooks'))
              const SkeletonGrid()
            else if (books.isEmpty)
              const EmptyNote('No books found', icon: Icons.menu_book_outlined)
            else ...[
              BookGrid(books: shown),
              if (shown.length < books.length) LoadMore(onTap: () => setState(() => _visible += 10)),
            ],
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}

class EbookCollectionScreen extends StatelessWidget {
  const EbookCollectionScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    c.loadAll(['ebooks', 'ebook_collections']);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final x = c.find('ebook_collections', id);
        if (x == null) return SitePage(children: [const EmptyNote('Collection not found')]);
        final books = c.list('ebooks').where((b) => b.s('collection') == x.s('title')).toList();
        return SitePage(
          background: Brand.sand,
          children: [
            CollectionHeader(image: x.opt('cover'), eyebrow: 'Collection', title: x.s('title'), description: x.s('description'), meta: '${books.length} books'),
            const SizedBox(height: 32),
            if (books.isEmpty) const EmptyNote('No books yet') else BookGrid(books: books),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}

/// The website's /media/ebooks/read/[id] page, with an offline copy.
class EbookScreen extends StatelessWidget {
  const EbookScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final c = scope.content;
    c.loadAll(['ebooks', 'ebook_collections']);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final saved = scope.downloads.savedOf(SavedKind.ebook).where((s) => s.id == id).firstOrNull;
        final book = c.find('ebooks', id) ?? (saved == null ? null : {...saved.data, 'id': id});
        if (book == null) {
          return SitePage(children: [if (!c.has('ebooks')) const SkeletonPage() else const EmptyNote('Book not found', icon: Icons.menu_book_outlined)]);
        }
        final arabic = book.s('language') == 'Arabic' || isArabic(book.s('title'));
        final related = c.list('ebooks').where((b) => b.id != id && b.s('language') == book.s('language')).take(4).toList();
        return SitePage(
          children: [
            Container(
              color: Brand.brownDark,
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.white70, padding: EdgeInsets.zero),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded, size: 16),
                      label: const Text('BACK TO LIBRARY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 170,
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
                          border: Border(left: BorderSide(color: Colors.white.withValues(alpha: 0.2), width: 4)),
                          boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 24, offset: Offset(0, 12))],
                        ),
                        child: ClipRRect(
                          borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
                          child: Img(book.opt('coverUrl')),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (book.s('language').isNotEmpty) _Badge(book.s('language'), color: Brand.gold, icon: Icons.public_rounded),
                      if (book.s('year').isNotEmpty) _Badge(book.s('year'), color: Colors.white.withValues(alpha: 0.12), icon: Icons.calendar_today_outlined),
                      _Badge(book.s('access').isEmpty ? 'Free' : book.s('access'), color: book.s('access') == 'Members Only' ? const Color(0xCCEF4444) : const Color(0xCC16A34A)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SmartText(
                    book.s('title'),
                    textAlign: TextAlign.center,
                    style: arabic ? const TextStyle(fontFamily: 'Tajawal', fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white) : agencyStyle(32, color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  if (book.s('author').isNotEmpty)
                    Text(
                      'AUTHOR: ${book.s('author').toUpperCase()}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: 0.6),
                    ),
                  if (book.s('publisher').isNotEmpty) ...[const SizedBox(height: 4), Text(book.s('publisher'), style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12))],
                  const SizedBox(height: 24),
                  ListenableBuilder(
                    listenable: scope.downloads,
                    builder: (context, _) {
                      final local = scope.downloads.localPath(ebookKey(id));
                      final url = book.s('fileUrl');
                      return Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Brand.brownDark,
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                              ),
                              onPressed: (local == null && url.isEmpty)
                                  ? null
                                  : () => pushFull(context, ReaderScreen(title: book.s('title'), path: local, url: url, bookId: id, author: book.s('author'))),
                              icon: const Icon(Icons.visibility_outlined, size: 18),
                              label: Text(local != null ? 'READ (OFFLINE COPY)' : 'READ ONLINE', style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (url.isNotEmpty)
                            DownloadButton(
                              saveKey: ebookKey(id),
                              onStart: () => scope.downloads.downloadEbook(book),
                              light: true,
                              label: 'DOWNLOAD (${(book.s('fileFormat').isEmpty ? 'PDF' : book.s('fileFormat')).toUpperCase()})',
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today_outlined, size: 14, color: Brand.gold),
                  const SizedBox(width: 6),
                  Text(
                    upperDate(book.d('createdAt')),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.gray, letterSpacing: 0.8),
                  ),
                  const SizedBox(width: 18),
                  if (book.s('fileSize').isNotEmpty) ...[
                    const Icon(Icons.description_outlined, size: 14, color: Brand.gold),
                    const SizedBox(width: 6),
                    Text(
                      book.s('fileSize'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.gray),
                    ),
                  ],
                ],
              ),
            ),
            LikeShareRow(collection: 'ebooks', id: id, likes: book.n('likes'), title: book.s('title'), webPath: '/media/ebooks/read/$id'),
            if (book.s('description').isNotEmpty) ...[
              const SizedBox(height: 28),
              SectionTitle(arabic ? 'حول الكتاب' : 'About this Book', divider: false, size: 24),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: SmartText(book.s('description'), style: const TextStyle(fontSize: 15, height: 1.75, color: Brand.brown)),
              ),
            ],
            const SizedBox(height: 32),
            CommentsSection(parentPath: 'ebooks/$id'),
            if (related.isNotEmpty) ...[const SizedBox(height: 40), const SectionTitle('You may also like', divider: false, size: 24), const SizedBox(height: 16), BookGrid(books: related)],
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {required this.color, this.icon});
  final String text;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 11, color: Colors.white), const SizedBox(width: 4)],
        Text(
          text.toUpperCase(),
          style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1.2),
        ),
      ],
    ),
  );
}

/// Full-screen PDF reader. Uses the saved copy when there is one, reopens at
/// the last page read, and keeps bookmarks on the phone.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.title, this.path, required this.url, this.bookId, this.author = ''});
  final String title;
  final String? path;
  final String url;
  final String? bookId;
  final String author;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

enum _PaperMode { day, sepia, night }

class _ReaderScreenState extends State<ReaderScreen> {
  final _controller = PdfViewerController();
  late final _searcher = PdfTextSearcher(_controller)..addListener(_onSearch);
  final _query = TextEditingController();
  int _page = 1;
  int _pages = 0;
  int _startPage = 1;
  bool _ready = false;
  bool _searching = false;
  bool _chrome = true;
  _PaperMode _mode = _PaperMode.day;
  List<int> _marks = [];
  SharedPreferences? _prefs;

  String get _key => widget.bookId ?? widget.url.hashCode.toString();

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _prefs = p;
        _startPage = p.getInt('book_page_$_key') ?? 1;
        _marks = (p.getStringList('book_marks_$_key') ?? const []).map(int.parse).toList();
        _mode = _PaperMode.values[(p.getInt('reader_mode') ?? 0).clamp(0, 2)];
      });
    });
  }

  @override
  void dispose() {
    _searcher.removeListener(_onSearch);
    _searcher.dispose();
    _query.dispose();
    super.dispose();
  }

  void _onSearch() {
    if (mounted) setState(() {});
  }

  void _onPage(int? n) {
    if (n == null) return;
    setState(() => _page = n);
    _prefs?.setInt('book_page_$_key', n);
  }

  void _toggleMark() {
    setState(() {
      _marks.contains(_page) ? _marks.remove(_page) : (_marks..add(_page)).sort();
    });
    _prefs?.setStringList('book_marks_$_key', [for (final m in _marks) '$m']);
  }

  void _cycleMode() {
    setState(() => _mode = _PaperMode.values[(_mode.index + 1) % 3]);
    _prefs?.setInt('reader_mode', _mode.index);
  }

  ColorFilter? get _filter => switch (_mode) {
    _PaperMode.day => null,
    _PaperMode.sepia => const ColorFilter.matrix([0.9, 0.05, 0, 0, 12, 0.03, 0.85, 0, 0, 8, 0, 0.03, 0.7, 0, 0, 0, 0, 0, 1, 0]),
    _PaperMode.night => const ColorFilter.matrix([-0.85, 0, 0, 0, 235, 0, -0.85, 0, 0, 226, 0, 0, -0.85, 0, 212, 0, 0, 0, 1, 0]),
  };

  Future<void> _showContents() async {
    if (!_ready) return;
    final outline = await _controller.document.loadOutline();
    if (!mounted) return;
    final rows = <(String, int?, int)>[];
    void walk(List<PdfOutlineNode> nodes, int depth) {
      for (final n in nodes) {
        rows.add((n.title, n.dest?.pageNumber, depth));
        walk(n.children, depth + 1);
      }
    }

    walk(outline, 0);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Brand.sand,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            Text('Contents', style: agencyStyle(26)),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('This book has no table of contents.', style: TextStyle(color: Brand.muted)),
              ),
            for (final (title, page, depth) in rows)
              ListTile(
                contentPadding: EdgeInsets.only(left: 12.0 * depth),
                title: Text(
                  title,
                  style: TextStyle(fontSize: 14, color: Brand.brownDark, fontWeight: depth == 0 ? FontWeight.w700 : FontWeight.w400),
                ),
                trailing: page == null ? null : Text('$page', style: const TextStyle(color: Brand.muted)),
                onTap: page == null
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        _controller.goToPage(pageNumber: page);
                      },
              ),
            if (_marks.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Bookmarks', style: agencyStyle(22)),
              for (final m in _marks)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bookmark_rounded, color: Brand.gold),
                  title: Text('Page $m', style: const TextStyle(color: Brand.brownDark)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _controller.goToPage(pageNumber: m);
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final params = PdfViewerParams(
      backgroundColor: switch (_mode) {
        _PaperMode.night => const Color(0xFF1E150A),
        _ => const Color(0xFFE9E1D4),
      },
      pageImageColorFilter: _filter,
      pageDropShadow: const BoxShadow(color: Color(0x2E432E16), blurRadius: 18, offset: Offset(0, 8)),
      pagePaintCallbacks: [_searcher.pageTextMatchPaintCallback],
      onPageChanged: _onPage,
      onViewerReady: (doc, c) {
        setState(() {
          _ready = true;
          _pages = doc.pages.length;
          _page = c.pageNumber ?? _startPage;
        });
      },
      viewerOverlayBuilder: (context, size, handle) => [GestureDetector(behavior: HitTestBehavior.translucent, onTap: () => setState(() => _chrome = !_chrome))],
      loadingBannerBuilder: (context, got, total) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Brand.gold),
            const SizedBox(height: 12),
            Text(total == null ? 'Opening book…' : 'Opening book… ${(got * 100 / total).round()}%', style: const TextStyle(color: Brand.muted)),
          ],
        ),
      ),
      errorBannerBuilder: (context, error, stack, ref) => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Could not open this book. If you are offline, download it first to read it without internet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Brand.muted),
          ),
        ),
      ),
    );
    final viewer = _prefs == null
        ? const SizedBox.shrink()
        : (widget.path != null
              ? PdfViewer.file(widget.path!, controller: _controller, params: params, initialPageNumber: _startPage)
              : PdfViewer.uri(Uri.parse(widget.url), controller: _controller, params: params, initialPageNumber: _startPage));
    return Scaffold(
      backgroundColor: const Color(0xFF2B1D0D),
      body: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: !_chrome
                ? SizedBox(height: pad.top)
                : Container(
                    color: const Color(0xFF2B1D0D),
                    padding: EdgeInsets.fromLTRB(16, pad.top + 6, 16, 12),
                    child: _searching
                        ? Row(
                            children: [
                              _Glass(
                                icon: Icons.close_rounded,
                                onTap: () {
                                  _searcher.resetTextSearch();
                                  _query.clear();
                                  setState(() => _searching = false);
                                },
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _query,
                                  autofocus: true,
                                  style: const TextStyle(color: Colors.white),
                                  cursorColor: Brand.gold,
                                  textInputAction: TextInputAction.search,
                                  decoration: InputDecoration(
                                    hintText: 'Search this book',
                                    hintStyle: const TextStyle(color: Colors.white38),
                                    filled: true,
                                    fillColor: Colors.white.withValues(alpha: 0.1),
                                    isDense: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                                  ),
                                  onSubmitted: (v) {
                                    if (v.trim().length > 1) _searcher.startTextSearch(v.trim());
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(_searcher.matches.isEmpty ? '' : '${(_searcher.currentIndex ?? 0) + 1}/${_searcher.matches.length}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                              IconButton(
                                onPressed: _searcher.matches.isEmpty ? null : _searcher.goToNextMatch,
                                icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              _Glass(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).maybePop()),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SmartText(
                                      widget.title,
                                      maxLines: 1,
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5),
                                    ),
                                    Text(
                                      [if (widget.author.isNotEmpty) widget.author, widget.path != null ? 'Offline copy' : 'Reading online'].join(' · '),
                                      style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11.5),
                                    ),
                                  ],
                                ),
                              ),
                              _Glass(icon: Icons.search_rounded, onTap: () => setState(() => _searching = true)),
                            ],
                          ),
                  ),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: viewer),
                if (_ready && _chrome)
                  Positioned(
                    right: 16,
                    top: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(color: const Color(0xBF2B1D0D), borderRadius: BorderRadius.circular(14)),
                      child: Text(
                        '$_page / $_pages',
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                if (_ready)
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    left: 16,
                    right: 16,
                    bottom: _chrome ? pad.bottom + 16 : -160,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                      decoration: BoxDecoration(
                        color: Brand.brownDark,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: const [BoxShadow(color: Color(0x662B1D0D), blurRadius: 30, offset: Offset(0, 12))],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Text('$_page', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 4,
                                    activeTrackColor: Brand.gold,
                                    inactiveTrackColor: Colors.white24,
                                    thumbColor: Brand.gold,
                                    overlayShape: SliderComponentShape.noOverlay,
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    child: Slider(
                                      value: _page.clamp(1, _pages < 1 ? 1 : _pages).toDouble(),
                                      min: 1,
                                      max: (_pages < 2 ? 2 : _pages).toDouble(),
                                      onChanged: (v) => setState(() => _page = v.round()),
                                      onChangeEnd: (v) => _controller.goToPage(pageNumber: v.round()),
                                    ),
                                  ),
                                ),
                              ),
                              Text('$_pages', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _Tool(icon: Icons.format_list_bulleted_rounded, tip: 'Contents and bookmarks', onTap: _showContents),
                              _Tool(icon: Icons.zoom_out_rounded, tip: 'Zoom out', onTap: () => _controller.zoomDown()),
                              _Tool(
                                icon: switch (_mode) {
                                  _PaperMode.day => Icons.light_mode_outlined,
                                  _PaperMode.sepia => Icons.coffee_outlined,
                                  _PaperMode.night => Icons.dark_mode_outlined,
                                },
                                tip: 'Page colour',
                                active: _mode != _PaperMode.day,
                                onTap: _cycleMode,
                              ),
                              _Tool(icon: Icons.zoom_in_rounded, tip: 'Zoom in', onTap: () => _controller.zoomUp()),
                              _Tool(icon: _marks.contains(_page) ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, tip: 'Bookmark this page', gold: true, onTap: _toggleMark),
                            ],
                          ),
                        ],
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

class _Glass extends StatelessWidget {
  const _Glass({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.1),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox(width: 44, height: 44, child: Icon(icon, color: Colors.white, size: 21)),
    ),
  );
}

class _Tool extends StatelessWidget {
  const _Tool({required this.icon, required this.tip, required this.onTap, this.active = false, this.gold = false});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool active;
  final bool gold;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tip,
    child: Material(
      color: active ? Brand.beige : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(width: 46, height: 42, child: Icon(icon, size: 22, color: active ? Brand.brownDark : (gold ? Brand.gold : Colors.white))),
      ),
    ),
  );
}
