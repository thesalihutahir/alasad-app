import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../widgets/media_row.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/smart_text.dart';
import 'audio_play_screen.dart';
import 'ebooks_screen.dart';
import 'podcast_play_screen.dart';
import 'podcasts_screen.dart' show youtubeThumb;
import 'video_screen.dart';

/// Media tab: one card per library, then the newest items across all of them.
class MediaScreen extends StatefulWidget {
  const MediaScreen({super.key});
  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  static const _cols = ['videos', 'audios', 'audio_series', 'podcasts', 'ebooks', 'gallery_albums'];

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
        DateTime when(Doc d) => d.d('date') ?? d.d('createdAt') ?? DateTime(0);
        final latest = <(String, Doc, String?, VoidCallback)>[
          for (final v in c.list('videos').take(4)) ('Video', v, youtubeThumb(v), () => push(context, VideoScreen(id: v.id))),
          for (final a in c.list('audios').take(4)) ('Audio', a, a.opt('thumbnail'), () => pushFull(context, AudioPlayScreen(id: a.id))),
          for (final p in c.list('podcasts').take(4)) ('Podcast', p, youtubeThumb(p), () => push(context, PodcastPlayScreen(id: p.id))),
          for (final e in c.list('ebooks').take(4)) ('eBook', e, e.opt('coverUrl'), () => push(context, EbookScreen(id: e.id))),
        ]..sort((a, b) => when(b.$2).compareTo(when(a.$2)));
        final loading = !c.has('audios');
        String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
        return SitePage(
          header: false,
          onRefresh: () => c.loadAll(_cols, force: true),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'DIGITAL ARCHIVE',
                          style: TextStyle(color: Brand.gold, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 2),
                        ),
                        Text('Media Library', style: agencyStyle(36, height: 1.0)),
                      ],
                    ),
                  ),
                  RoundIconButton(icon: Icons.search_rounded, tooltip: tr('Search'), dark: true, onTap: () => go(context, '/search')),
                ],
              ),
            ),
            const OfflineNote(),
            const SizedBox(height: 16),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final (label, path) in const [
                    ('Audios', '/media/audios'),
                    ('Videos', '/media/videos'),
                    ('Podcasts', '/media/podcasts'),
                    ('eBooks', '/media/ebooks'),
                    ('Gallery', '/media/gallery'),
                    ('Audio series', '/media/audios/series'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        label: Text(label),
                        onPressed: () => go(context, path),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFEFE8DE)),
                        shape: const StadiumBorder(),
                        labelStyle: const TextStyle(fontSize: 13, color: Brand.gray, fontFamily: 'Lato'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (loading)
              const Shimmer(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(child: Bone(height: 300, radius: 26)),
                      SizedBox(width: 12),
                      Expanded(child: Column(children: [Bone(height: 144, radius: 24), SizedBox(height: 12), Bone(height: 144, radius: 24)])),
                    ],
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  height: 300,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 115,
                        child: _PhotoCard(
                          title: 'Audio\nArchive',
                          meta: '${count(c.list('audios').length, 'lecture', 'lectures')} · ${count(c.list('audio_series').length, 'series', 'series')}',
                          image: 'assets/images/heroes/media-audios-hero.webp',
                          icon: Icons.headphones_outlined,
                          big: true,
                          onTap: () => go(context, '/media/audios'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 100,
                        child: Column(
                          children: [
                            Expanded(
                              child: _PhotoCard(
                                title: 'Videos',
                                meta: count(c.list('videos').length, 'video', 'videos'),
                                image: 'assets/images/heroes/media-videos-hero.webp',
                                onTap: () => go(context, '/media/videos'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: _PhotoCard(
                                title: 'Podcasts',
                                meta: count(c.list('podcasts').length, 'episode', 'episodes'),
                                image: 'assets/images/heroes/media-podcasts-hero.webp',
                                onTap: () => go(context, '/media/podcasts'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: _TileCard(
                      title: 'eBooks',
                      meta: count(c.list('ebooks').length, 'book', 'books'),
                      icon: Icons.menu_book_outlined,
                      color: Brand.beige,
                      onTap: () => go(context, '/media/ebooks'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TileCard(
                      title: 'Gallery',
                      meta: count(c.list('gallery_albums').length, 'album', 'albums'),
                      icon: Icons.photo_library_outlined,
                      color: Colors.white,
                      onTap: () => go(context, '/media/gallery'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 26, 20, 8),
              child: Text('Latest Releases', style: agencyStyle(23)),
            ),
            if (loading)
              const SkeletonList(count: 4)
            else if (latest.isEmpty)
              const EmptyNote('Nothing here yet')
            else
              for (final (type, d, img, onTap) in latest.take(8))
                ListenableBuilder(
                  listenable: AppScope.of(context).player,
                  builder: (context, _) {
                    final playing = (type == 'Audio' || type == 'Podcast') && AppScope.of(context).player.current?.id == d.id;
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                      child: Material(
                        color: playing ? const Color(0xFFFFF8EF) : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: playing ? BorderSide(color: Brand.gold.withValues(alpha: 0.4)) : BorderSide.none,
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: onTap,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: SizedBox(width: 54, height: 54, child: Img(img)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (playing)
                                        const NowPlayingTag()
                                      else
                                        Text(
                                          [
                                            type,
                                            if ((d.s('category').isNotEmpty ? d.s('category') : d.s('language')).isNotEmpty) (d.s('category').isNotEmpty ? d.s('category') : d.s('language')),
                                          ].join(' · ').toUpperCase(),
                                          style: const TextStyle(fontSize: 10, color: Brand.gold, fontWeight: FontWeight.w700, letterSpacing: 1.2),
                                        ),
                                      const SizedBox(height: 2),
                                      SmartText(
                                        d.s('title'),
                                        maxLines: 1,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Brand.brownDark),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(shortDate(when(d)), style: const TextStyle(fontSize: 11, color: Brand.muted)),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded, color: Color(0xFFC3B8A8)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
          ],
        );
      },
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.title, required this.meta, required this.image, required this.onTap, this.icon, this.big = false});
  final String title;
  final String meta;
  final String image;
  final IconData? icon;
  final bool big;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(big ? 26 : 24),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Img(image),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x1A2B1D0D), Color(0xE02B1D0D)]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (icon != null)
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                        child: Icon(icon, color: Colors.white, size: 18),
                      ),
                    const Spacer(),
                    const Icon(Icons.north_east_rounded, color: Colors.white, size: 20),
                  ],
                ),
                const Spacer(),
                Text(title, style: agencyStyle(big ? 27 : 21, color: Colors.white, height: 1.0)),
                const SizedBox(height: 4),
                Text(meta, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _TileCard extends StatelessWidget {
  const _TileCard({required this.title, required this.meta, required this.icon, required this.color, required this.onTap});
  final String title;
  final String meta;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(24),
    child: InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: SizedBox(
        height: 96,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: Brand.gold, size: 21),
                  const Spacer(),
                  const Icon(Icons.north_east_rounded, color: Brand.brownDark, size: 19),
                ],
              ),
              const Spacer(),
              Text(title, style: agencyStyle(20)),
              Text(meta, style: const TextStyle(fontSize: 11, color: Brand.muted)),
            ],
          ),
        ),
      ),
    ),
  );
}
