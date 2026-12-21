import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/comments.dart';
import '../widgets/now_playing_card.dart';
import '../widgets/smart_text.dart';
import '../widgets/youtube_box.dart';
import 'podcasts_screen.dart';
import 'videos_screen.dart';

/// The website's /media/videos/[id] page. Videos stream from YouTube, so they
/// need internet; everything else on the page works offline.
class VideoScreen extends StatefulWidget {
  const VideoScreen({super.key, required this.id});
  final String id;
  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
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
        final v = c.find('videos', widget.id);
        if (v == null) {
          return SitePage(
            children: [
              if (!c.has('videos'))
                const SkeletonPage()
              else ...[
                const EmptyNote('Video Not Found', icon: Icons.videocam_off_outlined),
                DashedButton('Browse Videos', onTap: () => go(context, '/media/videos')),
              ],
            ],
          );
        }
        final pl = c.list('video_playlists').where((p) => inPlaylist(v, p)).firstOrNull;
        final related = byDate(c.list('videos').where((x) => x.id != v.id && (pl != null ? inPlaylist(x, pl) : x.s('category') == v.s('category'))).toList(), newestFirst: true);
        return SitePage(
          children: [
            Stack(
              children: [
                PlayBand(back: 'Back to Videos', label: 'Now Watching', onBack: () => Navigator.of(context).maybePop()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 76, 20, 0),
                  child: v.s('videoId').isEmpty ? AspectRatio(aspectRatio: 16 / 9, child: Img(youtubeThumb(v))) : YoutubeBox(videoId: v.s('videoId'), thumbnail: youtubeThumb(v)),
                ),
              ],
            ),
            if (c.offline)
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Text('Videos play from YouTube and need internet.', style: TextStyle(fontSize: 12.5, color: Brand.gray)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (v.s('category').isNotEmpty) Tag(v.s('category')),
                      Text(longDate(v.d('date') ?? v.d('createdAt')), style: const TextStyle(fontSize: 12, color: Brand.lightGray)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SmartText(v.s('title'), style: agencyStyle(28)),
                  if (v.s('playlist').isNotEmpty) ...[const SizedBox(height: 4), Text(v.s('playlist'), style: const TextStyle(color: Brand.gray, fontSize: 13.5))],
                ],
              ),
            ),
            LikeShareRow(collection: 'videos', id: v.id, likes: v.n('likes'), title: v.s('title'), webPath: '/media/videos/${v.id}'),
            if (v.s('description').isNotEmpty) ...[
              const SizedBox(height: 32),
              const SectionTitle('About this video', divider: false),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: SmartText(v.s('description'), style: const TextStyle(fontSize: 15, height: 1.7, color: Brand.brown)),
              ),
            ],
            const SizedBox(height: 32),
            CommentsSection(parentPath: 'videos/${v.id}'),
            if (related.isNotEmpty) ...[
              const SizedBox(height: 40),
              SectionTitle(
                pl != null ? 'More in Series' : 'Related Videos',
                action: pl != null ? 'View All' : null,
                onAction: pl == null ? null : () => push(context, VideoPlaylistScreen(id: pl.id)),
                divider: false,
              ),
              const SizedBox(height: 12),
              for (final x in related.take(6)) VideoRow(v: x),
            ],
            const SizedBox(height: 24),
            DashedButton('Browse Videos', onTap: () => go(context, '/media/videos')),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}
