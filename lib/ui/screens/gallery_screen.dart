import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/smart_text.dart';
import 'audios_screen.dart' show CollectionHeader;

const _ratios = [3 / 4, 4 / 3, 1.0, 3 / 5];

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});
  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['gallery_albums', 'gallery_photos']);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final albums = c.list('gallery_albums');
        final photos = c.list('gallery_photos');
        return SitePage(
          onRefresh: () => c.loadAll(['gallery_albums', 'gallery_photos'], force: true),
          children: [
            const OfflineNote(),
            const LightHero(
              image: 'assets/images/heroes/media-gallery-hero.webp',
              title: 'Photo Gallery',
              subtitle: 'Visual moments from our journey in serving the community, spreading knowledge, and building the future.',
            ),
            if (albums.isNotEmpty) ...[
              const SizedBox(height: 36),
              SectionTitle('Event Albums', divider: false, size: 26, action: 'View all', onAction: () => push(context, const AlbumsScreen())),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final w = (box.maxWidth - 16) / 2;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 22,
                      children: [
                        for (final a in albums)
                          SizedBox(
                            width: w,
                            child: AlbumFolder(album: a, count: photos.where((p) => p.s('albumId') == a.id).length),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 40),
            const SectionTitle('Recent Moments', divider: false, size: 26),
            const SizedBox(height: 18),
            if (!c.has('gallery_photos'))
              const SkeletonGrid(ratio: 0.8)
            else if (photos.isEmpty)
              const EmptyNote('No photos added yet.', icon: Icons.photo_outlined)
            else
              Masonry(photos: photos.take(40).toList()),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}

/// Album card with the website's stacked-folder look.
class AlbumFolder extends StatelessWidget {
  const AlbumFolder({super.key, required this.album, required this.count});
  final Doc album;
  final int count;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => push(context, AlbumScreen(id: album.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              children: [
                Positioned(left: 12, right: 4, top: 8, bottom: 0, child: _sheet(const Color(0xFFE5E7EB))),
                Positioned(left: 6, right: 2, top: 4, bottom: 4, child: _sheet(const Color(0xFFD1D5DB))),
                Positioned.fill(
                  bottom: 8,
                  right: 8,
                  child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Img(album.opt('cover'))),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(album.s('title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: agencyStyle(19)),
          const SizedBox(height: 2),
          Text('$count PHOTOS${album.d('createdAt') == null ? '' : '  ·  ${monthYear(album.d('createdAt'))}'}', style: const TextStyle(fontSize: 10, color: Brand.lightGray, letterSpacing: 1)),
        ],
      ),
    );
  }

  Widget _sheet(Color c) => DecoratedBox(
    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(16)),
  );
}

/// Two-column staggered photo wall. Tap a photo to view it full screen.
class Masonry extends StatelessWidget {
  const Masonry({super.key, required this.photos, this.album});
  final List<Doc> photos;
  final String? album;

  @override
  Widget build(BuildContext context) {
    final cols = [<int>[], <int>[]];
    final heights = [0.0, 0.0];
    for (var i = 0; i < photos.length; i++) {
      final col = heights[0] <= heights[1] ? 0 : 1;
      cols[col].add(i);
      heights[col] += 1 / _ratios[i % _ratios.length];
    }
    Widget tile(int i) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: () => pushFull(context, PhotoViewer(photos: photos, index: i, album: album)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(aspectRatio: _ratios[i % _ratios.length], child: Img(photos[i].opt('url'))),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Column(children: [for (final i in cols[0]) tile(i)])),
          const SizedBox(width: 14),
          Expanded(child: Column(children: [for (final i in cols[1]) tile(i)])),
        ],
      ),
    );
  }
}

class AlbumScreen extends StatelessWidget {
  const AlbumScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    c.loadAll(['gallery_albums', 'gallery_photos']);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final a = c.find('gallery_albums', id);
        if (a == null) return SitePage(children: [const EmptyNote('Album not found')]);
        final photos = c.list('gallery_photos').where((p) => p.s('albumId') == id).toList();
        return SitePage(
          children: [
            CollectionHeader(image: a.opt('cover'), eyebrow: 'Album', title: a.s('title'), description: a.s('description'), meta: trN(photos.length, 'photos')),
            const SizedBox(height: 28),
            if (photos.isEmpty) const EmptyNote('No photos found.', icon: Icons.photo_outlined) else Masonry(photos: photos, album: a.s('title')),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}

/// Full-screen photo viewer: swipe or tap the arrows for the previous / next photo
/// in the album, pinch to zoom, save to the phone's Pictures, share.
/// Tap the photo to hide or show the controls.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.photos, required this.index, this.album});
  final List<Doc> photos;
  final int index;

  /// Album name shown at the top, when known.
  final String? album;
  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _page = PageController(initialPage: widget.index);
  late final _strip = ScrollController();
  late int _i = widget.index;
  bool _chrome = true;
  bool _saving = false;

  Doc get _photo => widget.photos[_i];
  String get _url => _photo.s('url');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerThumb(jump: true));
  }

  @override
  void dispose() {
    _page.dispose();
    _strip.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (i < 0 || i >= widget.photos.length) return;
    _page.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  void _centerThumb({bool jump = false}) {
    if (!_strip.hasClients) return;
    const w = 58.0;
    final target = (_i * w - (_strip.position.viewportDimension - 52) / 2).clamp(0.0, _strip.position.maxScrollExtent);
    jump ? _strip.jumpTo(target) : _strip.animateTo(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> _save() async {
    if (_url.isEmpty || _saving) return;
    if (kIsWeb) {
      // iPhone web app: open the photo; Safari's own "Save to Photos" does the rest.
      await launchUrl(Uri.parse(_url), mode: LaunchMode.externalApplication);
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    String msg;
    try {
      final res = await http.get(Uri.parse(_url));
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final type = res.headers['content-type'] ?? 'image/jpeg';
      final ext = type.contains('png') ? 'png' : type.contains('webp') ? 'webp' : 'jpg';
      final dir = await getTemporaryDirectory();
      final name = 'alasad_${_photo.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final f = File('${dir.path}/$name');
      await f.writeAsBytes(res.bodyBytes);
      final saved = await FileDownloader().moveFileToSharedStorage(f.path, SharedStorage.images, directory: 'Al-Asad', mimeType: type);
      msg = saved == null ? 'Could not save the photo.' : 'Saved to your Pictures (Al-Asad folder).';
    } catch (_) {
      msg = 'Could not save the photo. Check your connection and try again.';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.photos.length;
    final caption = [_photo.s('caption'), _photo.s('title')].firstWhere((x) => x.isNotEmpty, orElse: () => '');
    final pad = MediaQuery.paddingOf(context);
    Widget fade(Widget child) => AnimatedOpacity(
      opacity: _chrome ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      child: IgnorePointer(ignoring: !_chrome, child: child),
    );
    Widget round(IconData icon, String tip, VoidCallback? onTap, {bool dark = false}) => Tooltip(
      message: tip,
      child: Opacity(
        opacity: onTap == null ? 0.35 : 1,
        child: Material(
          color: dark ? Colors.black.withValues(alpha: 0.4) : Colors.white.withValues(alpha: 0.1),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 40, height: 40, child: Icon(icon, color: Colors.white, size: 20)),
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFF0D0905),
      body: Stack(
        children: [
          PageView.builder(
            controller: _page,
            itemCount: n,
            onPageChanged: (i) {
              setState(() => _i = i);
              _centerThumb();
            },
            itemBuilder: (context, i) => GestureDetector(
              onTap: () => setState(() => _chrome = !_chrome),
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(child: Img(widget.photos[i].opt('url'), fit: BoxFit.contain)),
              ),
            ),
          ),
          // Top: close, counter, album name.
          Positioned(
            left: 16,
            right: 16,
            top: pad.top + 10,
            child: fade(
              Row(
                children: [
                  round(Icons.close_rounded, 'Close', () => Navigator.of(context).maybePop()),
                  Expanded(
                    child: Text('${_i + 1} / $n', textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                  round(Icons.share_outlined, 'Share', _url.isEmpty ? null : () => SharePlus.instance.share(ShareParams(text: _url))),
                ],
              ),
            ),
          ),
          // Side arrows.
          if (n > 1) ...[
            Positioned(left: 10, top: 0, bottom: 0, child: Center(child: fade(round(Icons.chevron_left_rounded, 'Previous photo', _i > 0 ? () => _go(_i - 1) : null, dark: true)))),
            Positioned(right: 10, top: 0, bottom: 0, child: Center(child: fade(round(Icons.chevron_right_rounded, 'Next photo', _i < n - 1 ? () => _go(_i + 1) : null, dark: true)))),
          ],
          // Bottom: caption, thumbnails, actions.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: fade(
              Container(
                padding: EdgeInsets.fromLTRB(0, 28, 0, pad.bottom + 16),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000D0905), Color(0xF20D0905)]),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if ((widget.album ?? '').isNotEmpty) Text(widget.album!, maxLines: 1, overflow: TextOverflow.ellipsis, style: agencyStyle(20, color: Colors.white)),
                          if (shortDate(_photo.d('createdAt')).isNotEmpty)
                            Text(shortDate(_photo.d('createdAt')), style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 12)),
                          if (caption.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            SmartText(caption, maxLines: 3, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13.5, height: 1.45)),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder(), minimumSize: const Size.fromHeight(44)),
                        onPressed: _url.isEmpty || _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.download_rounded, size: 19),
                        label: Text(_saving ? 'Saving…' : 'Download', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    if (n > 1) ...[
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 52,
                        child: ListView.builder(
                          controller: _strip,
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: n,
                          itemBuilder: (context, i) => GestureDetector(
                            onTap: () => _go(i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 52,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: i == _i ? Brand.gold : Colors.transparent, width: 2),
                              ),
                              child: Opacity(
                                opacity: i == _i ? 1 : 0.55,
                                child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Img(widget.photos[i].opt('url'))),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// All photo albums (the website's /media/gallery/albums page).
class AlbumsScreen extends StatelessWidget {
  const AlbumsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    c.loadAll(['gallery_albums', 'gallery_photos']);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final albums = c.list('gallery_albums');
        final photos = c.list('gallery_photos');
        return SitePage(
          onRefresh: () => c.loadAll(['gallery_albums', 'gallery_photos'], force: true),
          children: [
            const OfflineNote(),
            const LightHero(image: 'assets/images/heroes/media-gallery-hero.webp', title: 'Event Albums', subtitle: 'Every album from our events and programmes.'),
            const SizedBox(height: 28),
            if (!c.has('gallery_albums'))
              const SkeletonGrid(ratio: 0.8)
            else if (albums.isEmpty)
              const EmptyNote('No albums yet.', icon: Icons.photo_library_outlined)
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final w = (box.maxWidth - 16) / 2;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 22,
                      children: [for (final a in albums) SizedBox(width: w, child: AlbumFolder(album: a, count: photos.where((p) => p.s('albumId') == a.id).length))],
                    );
                  },
                ),
              ),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}
