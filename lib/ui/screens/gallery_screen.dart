import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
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
              const SectionTitle('Event Albums', divider: false, size: 26),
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
  const Masonry({super.key, required this.photos});
  final List<Doc> photos;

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
        onTap: () => pushFull(context, PhotoViewer(photos: photos, index: i)),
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
            CollectionHeader(image: a.opt('cover'), eyebrow: 'Album', title: a.s('title'), description: a.s('description'), meta: '${photos.length} photos'),
            const SizedBox(height: 28),
            if (photos.isEmpty) const EmptyNote('No photos found.', icon: Icons.photo_outlined) else Masonry(photos: photos),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}

class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.photos, required this.index});
  final List<Doc> photos;
  final int index;
  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _page = PageController(initialPage: widget.index);
  late int _i = widget.index;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_i + 1} / ${widget.photos.length}', style: const TextStyle(color: Colors.white70, fontSize: 14)),
        centerTitle: true,
      ),
      body: PageView.builder(
        controller: _page,
        itemCount: widget.photos.length,
        onPageChanged: (i) => setState(() => _i = i),
        itemBuilder: (context, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(child: Img(widget.photos[i].opt('url'), fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
