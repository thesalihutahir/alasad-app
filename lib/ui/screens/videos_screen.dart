import 'package:material_ui/material_ui.dart';

import 'package:alasad_app/l10n/lang.dart';
import '../../data/content.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/media_row.dart';
import 'audios_screen.dart';
import 'podcasts_screen.dart';
import 'video_screen.dart';

class VideoRow extends StatelessWidget {
  const VideoRow({super.key, required this.v});
  final Doc v;
  @override
  Widget build(BuildContext context) => MediaRow(
    title: v.s('title'),
    image: youtubeThumb(v),
    wideThumb: true,
    tag: v.s('category'),
    date: slashDate(v.d('date') ?? v.d('createdAt')),
    subtitle: v.s('playlist').isEmpty ? null : v.s('playlist'),
    onTap: () => push(context, VideoScreen(id: v.id)),
    trailing: const Icon(Icons.play_circle_outline_rounded, color: Brand.gold, size: 30),
  );
}

class VideosScreen extends StatefulWidget {
  const VideosScreen({super.key});
  @override
  State<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends State<VideosScreen> {
  String _q = '';
  String _lang = 'All Videos';
  bool _newest = true;
  int _visible = 20;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['videos', 'video_playlists']);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final vids = c.list('videos');
        final pls = c.list('video_playlists');
        final q = _q.toLowerCase();
        final filtered = byDate(
          vids.where((v) => (_lang == 'All Videos' || v.s('category') == _lang) && (q.isEmpty || v.s('title').toLowerCase().contains(q) || v.s('playlist').toLowerCase().contains(q))).toList(),
          newestFirst: _newest,
        );
        final shown = filtered.take(_visible).toList();
        return SitePage(
          onRefresh: () => c.loadAll(['videos', 'video_playlists'], force: true),
          children: [
            const OfflineNote(),
            const DarkHero(
              image: 'assets/images/heroes/media-videos-hero.webp',
              badge: 'Digital Archive',
              badgeIcon: Icons.play_circle_outline_rounded,
              title: 'Video Library',
              subtitle: 'Curated lectures, sermons, and event highlights.',
            ),
            if (pls.isNotEmpty) ...[
              const SizedBox(height: 48),
              SectionTitle('Featured Series', action: 'View All', onAction: () => go(context, '/media/videos/playlists'), divider: false),
              const SizedBox(height: 8),
              CoverRow(
                items: [
                  for (final p in pls.take(8))
                    (
                      title: p.s('title'),
                      image: p.opt('cover'),
                      count: vids.where((v) => inPlaylist(v, p)).length,
                      icon: Icons.video_library_outlined,
                      onTap: () => push(context, VideoPlaylistScreen(id: p.id)),
                    ),
                ],
              ),
              const SizedBox(height: 32),
              const Divider(color: Color(0xFFF3F4F6)),
            ],
            const SizedBox(height: 40),
            SearchBox(hint: 'Find a video...', onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 28),
            FilterPills(options: const ['All Videos', ...languages], selected: _lang, onSelected: (v) => setState(() => _lang = v)),
            const SizedBox(height: 44),
            ListHeader(title: 'Recent Videos', newestFirst: _newest, onToggle: () => setState(() => _newest = !_newest)),
            const SizedBox(height: 20),
            if (!c.has('videos'))
              const SkeletonList(wide: true)
            else if (filtered.isEmpty)
              const EmptyNote('No videos found', icon: Icons.videocam_off_outlined)
            else ...[
              for (final v in shown) VideoRow(v: v),
              if (shown.length < filtered.length) LoadMore(onTap: () => setState(() => _visible += 20)),
              ShowingCount(shown.length, filtered.length, 'videos'),
            ],
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}

class VideoPlaylistsScreen extends StatefulWidget {
  const VideoPlaylistsScreen({super.key});
  @override
  State<VideoPlaylistsScreen> createState() => _VideoPlaylistsScreenState();
}

class _VideoPlaylistsScreenState extends State<VideoPlaylistsScreen> {
  String _lang = 'All';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['videos', 'video_playlists']);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final vids = c.list('videos');
        final list = c.list('video_playlists').where((p) => _lang == 'All' || p.s('category') == _lang).toList();
        return SitePage(
          children: [
            const OfflineNote(),
            const DarkHero(image: 'assets/images/heroes/media-videos-hero.webp', badge: 'Playlists', badgeIcon: Icons.video_library_outlined, title: 'Video Series'),
            const SizedBox(height: 32),
            FilterPills(options: const ['All', ...languages], selected: _lang, onSelected: (v) => setState(() => _lang = v)),
            const SizedBox(height: 32),
            if (list.isEmpty)
              const EmptyNote('No series found', icon: Icons.video_library_outlined)
            else
              for (final p in list)
                SeriesCard(
                  title: p.s('title'),
                  image: p.opt('cover'),
                  description: p.s('description'),
                  meta: '${vids.where((v) => inPlaylist(v, p)).length} videos${p.s('category').isEmpty ? '' : '  ·  ${p.s('category')}'}',
                  action: 'View Playlist',
                  onTap: () => push(context, VideoPlaylistScreen(id: p.id)),
                ),
            const SizedBox(height: 32),
          ],
        );
      },
    );
  }
}

class VideoPlaylistScreen extends StatefulWidget {
  const VideoPlaylistScreen({super.key, required this.id});
  final String id;
  @override
  State<VideoPlaylistScreen> createState() => _VideoPlaylistScreenState();
}

class _VideoPlaylistScreenState extends State<VideoPlaylistScreen> {
  bool _newest = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['videos', 'video_playlists']);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final p = c.find('video_playlists', widget.id);
        if (p == null) return SitePage(children: [const EmptyNote('Playlist not found')]);
        final vids = byDate(c.list('videos').where((v) => inPlaylist(v, p)).toList(), newestFirst: _newest);
        return SitePage(
          children: [
            const OfflineNote(),
            CollectionHeader(image: p.opt('cover'), eyebrow: 'Video Series', title: p.s('title'), description: p.s('description'), meta: trN(vids.length, 'videos')),
            const SizedBox(height: 32),
            ListHeader(title: 'Videos', newestFirst: _newest, onToggle: () => setState(() => _newest = !_newest)),
            const SizedBox(height: 16),
            if (vids.isEmpty) const EmptyNote('No videos yet') else for (final v in vids) VideoRow(v: v),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}
