import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';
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
import '../widgets/kit.dart';
import '../widgets/now_playing_card.dart';
import '../widgets/smart_text.dart';
import 'audios_screen.dart' show languages, CollectionHeader, SeriesCard;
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
    return Pressable(
      onTap: () => push(context, EbookScreen(id: book.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(borderRadius: BorderRadius.circular(16), child: Img(book.opt('coverUrl'))),
                if (book.s('language').isNotEmpty)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(20)),
                      child: Text(
                        book.s('language'),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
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
                child: Reveal(child: BookCard(book: b)),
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
  String _lang = 'All';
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
          if (_lang != 'All' && b.s('language') != _lang) return false;
          if (_access == 'Free Books' && b.s('access') != 'Free') return false;
          if (_access == 'Members Only' && b.s('access') != 'Members Only') return false;
          if (_publisher == 'Al-Asad Foundation' && b.s('publisher') != foundation) return false;
          if (_publisher == 'External' && b.s('publisher') == foundation) return false;
          return true;
        }).toList();
        final cols = c.list('ebook_collections').where((x) => _lang == 'All' || x.s('category') == _lang).toList();
        final shown = books.take(_visible).toList();
        return SitePage(
          background: Brand.sand,
          onRefresh: () => c.loadAll(['ebooks', 'ebook_collections'], force: true),
          children: [
            const OfflineNote(),
            const LightHero(
              image: 'assets/images/heroes/media-ebooks-hero.webp',
              title: 'eBooks & Publications',
              subtitle: 'Read and download books, papers and pamphlets, free.',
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
                    for (final l in ['All', ...languages])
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
              SectionTitle('Collections', divider: false, action: 'View all', onAction: () => push(context, const EbookCollectionsScreen())),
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(_lang == 'All' ? 'All books' : '$_lang books', style: agencyStyle(23)),
                  ),
                  _FilterSelect(icon: Icons.lock_outline_rounded, value: _access, options: const ['All Access', 'Free Books', 'Members Only'], onChanged: (v) => setState(() => _access = v)),
                  _FilterSelect(icon: Icons.apartment_rounded, value: _publisher, options: const ['All Publishers', 'Al-Asad Foundation', 'External'], onChanged: (v) => setState(() => _publisher = v)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (!c.has('ebooks'))
              const SkeletonGrid()
            else if (books.isEmpty)
              const EmptyNote('No books found. Try another filter, or choose All.', icon: Icons.menu_book_outlined)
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

/// A compact dropdown pill, like the website's CustomFilterSelect.
class _FilterSelect extends StatelessWidget {
  const _FilterSelect({required this.icon, required this.value, required this.options, required this.onChanged});
  final IconData icon;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = value != options.first;
    return PopupMenuButton<String>(
      initialValue: value,
      onSelected: onChanged,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (_) => [
        for (final o in options)
          PopupMenuItem(
            value: o,
            child: Text(o, style: TextStyle(fontSize: 13.5, fontWeight: o == value ? FontWeight.w700 : FontWeight.w400, color: o == value ? Brand.gold : Brand.brownDark)),
          ),
      ],
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? Brand.brownDark : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? Brand.brownDark : const Color(0xFFEBE6DF)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? Colors.white : Brand.gold),
            const SizedBox(width: 6),
            Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: active ? Colors.white : Brand.brownDark)),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, size: 16, color: active ? Colors.white : Brand.muted),
          ],
        ),
      ),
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
            CollectionHeader(image: x.opt('cover'), eyebrow: 'Collection', title: x.s('title'), description: x.s('description'), meta: trN(books.length, 'books')),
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
        final fmt = (book.s('fileFormat').isEmpty ? 'PDF' : book.s('fileFormat')).toUpperCase();
        return SitePage(
          children: [
            DetailHeader(
              title: book.s('title'),
              cover: book.opt('coverUrl'),
              shape: CoverShape.book,
              backLabel: 'Library',
              onBack: () => Navigator.of(context).maybePop(),
              chips: [book.s('language'), book.s('access').isEmpty ? 'Free' : book.s('access'), if (book.s('year').isNotEmpty) book.s('year')],
              subtitle: book.s('author').isEmpty ? null : 'by ${book.s('author')}',
              meta: book.s('publisher'),
              child: ListenableBuilder(
                listenable: scope.downloads,
                builder: (context, _) {
                  final local = scope.downloads.localPath(ebookKey(id));
                  final url = book.s('fileUrl');
                  final state = scope.downloads.stateOf(ebookKey(id));
                  final progress = scope.downloads.progressOf(ebookKey(id));
                  return ActionPair(
                    PrimaryAction(
                      label: local != null ? 'Read offline' : 'Read online',
                      icon: Icons.chrome_reader_mode_outlined,
                      onTap: (local == null && url.isEmpty)
                          ? null
                          : () => pushFull(context, ReaderScreen(title: book.s('title'), path: local, url: url, bookId: id, author: book.s('author'))),
                    ),
                    url.isEmpty && local == null
                        ? null
                        : SecondaryAction(
                            label: switch (state) {
                              DownloadState.done => 'Saved',
                              DownloadState.running => 'Saving ${(progress * 100).round()}%',
                              DownloadState.queued => 'Waiting…',
                              _ => 'Download $fmt',
                            },
                            icon: state == DownloadState.done ? Icons.download_done_rounded : Icons.download_rounded,
                            active: state == DownloadState.done,
                            onTap: state == DownloadState.none || state == DownloadState.failed ? () => scope.downloads.downloadEbook(book) : null,
                          ),
                  );
                },
              ),
            ),
            InfoStrip(
              facts: [
                (icon: Icons.calendar_today_outlined, label: shortDate(book.d('createdAt'))),
                (icon: Icons.description_outlined, label: [fmt, book.s('fileSize')].where((x) => x.isNotEmpty).join(' · ')),
                if (book.s('collection').isNotEmpty) (icon: Icons.collections_bookmark_outlined, label: book.s('collection')),
              ],
              trailing: LikeShareRow(collection: 'ebooks', id: id, likes: book.n('likes'), title: book.s('title'), webPath: '/media/ebooks/read/$id', compact: true),
            ),
            if (book.s('description').isNotEmpty)
              Panel(
                title: arabic ? 'حول الكتاب' : 'About this book',
                icon: Icons.menu_book_outlined,
                child: Prose(book.s('description')),
              ),
            CommentsSection(parentPath: 'ebooks/$id'),
            if (related.isNotEmpty)
              Panel(
                title: 'You may also like',
                child: Column(
                  children: [
                    for (final b in related)
                      RelatedRow(
                        title: b.s('title'),
                        image: b.opt('coverUrl'),
                        shape: CoverShape.book,
                        meta: [b.s('author'), b.s('language')].where((x) => x.isNotEmpty).join(' · '),
                        onTap: () => push(context, EbookScreen(id: b.id)),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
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
              ? kIsWeb
                  ? PdfViewer.uri(Uri.parse(widget.path!), controller: _controller, params: params, initialPageNumber: _startPage)
                  : PdfViewer.file(widget.path!, controller: _controller, params: params, initialPageNumber: _startPage)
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
                                    hintText: tr('Search this book'),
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

/// All eBook collections (the website's /media/ebooks/collections page).
class EbookCollectionsScreen extends StatefulWidget {
  const EbookCollectionsScreen({super.key});
  @override
  State<EbookCollectionsScreen> createState() => _EbookCollectionsScreenState();
}

class _EbookCollectionsScreenState extends State<EbookCollectionsScreen> {
  String _lang = 'All';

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
        final books = c.list('ebooks');
        final list = c.list('ebook_collections').where((x) => _lang == 'All' || x.s('category') == _lang).toList();
        return SitePage(
          onRefresh: () => c.loadAll(['ebooks', 'ebook_collections'], force: true),
          children: [
            const OfflineNote(),
            const LightHero(image: 'assets/images/heroes/media-ebooks-hero.webp', title: 'eBook Collections', subtitle: 'Books gathered by series and subject.'),
            const SizedBox(height: 28),
            FilterPills(options: const ['All', ...languages], selected: _lang, onSelected: (v) => setState(() => _lang = v)),
            const SizedBox(height: 28),
            if (!c.has('ebook_collections'))
              const SkeletonGrid()
            else if (list.isEmpty)
              const EmptyNote('No collections found', icon: Icons.collections_bookmark_outlined)
            else
              for (final x in list)
                SeriesCard(
                  title: x.s('title'),
                  image: x.opt('cover'),
                  description: x.s('description'),
                  meta: '${books.where((b) => b.s('collection') == x.s('title')).length} books${x.s('category').isEmpty ? '' : '  ·  ${x.s('category')}'}',
                  action: 'View Collection',
                  onTap: () => push(context, EbookCollectionScreen(id: x.id)),
                ),
            const SizedBox(height: 32),
          ],
        );
      },
    );
  }
}
