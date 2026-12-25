import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../../config.dart';
import '../../data/content.dart';
import '../../data/video_file.dart';
import '../../services/downloads.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/kit.dart';
import '../widgets/comments.dart';
import '../widgets/now_playing_card.dart';
import '../widgets/aef_video_player.dart';
import '../widgets/download_button.dart';
import '../widgets/youtube_box.dart';
import 'podcasts_screen.dart';
import 'videos_screen.dart';

/// The website's /media/videos/[id] page. Uploaded videos can be saved for
/// offline; YouTube videos need internet. Everything else works offline.
class VideoScreen extends StatefulWidget {
  const VideoScreen({super.key, required this.id, this.start = 0});
  final String id;

  /// Seconds to start from (a shared ?t= link).
  final int start;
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
    final scope = AppScope.of(context);
    final c = scope.content;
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
        final file = videoFileOf(v);
        final pl = c.list('video_playlists').where((p) => inPlaylist(v, p)).firstOrNull;
        final inOrder = pl == null ? <Doc>[] : byDate(c.list('videos').where((x) => inPlaylist(x, pl)).toList(), newestFirst: false);
        final at = inOrder.indexWhere((x) => x.id == v.id);
        final nextVideo = at >= 0 && at < inOrder.length - 1 ? inOrder[at + 1] : null;
        final related = byDate(c.list('videos').where((x) => x.id != v.id && (pl != null ? inPlaylist(x, pl) : x.s('category') == v.s('category'))).toList(), newestFirst: true);
        return SitePage(
          children: [
            DetailHeader(
              title: v.s('title'),
              shape: CoverShape.none,
              backdrop: youtubeThumb(v),
              backLabel: 'Videos',
              titleAbove: true,
              onBack: () => Navigator.of(context).maybePop(),
              top: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: file != null
                    ? AefVideoPlayer(
                        key: ValueKey(v.id),
                        url: videoFileUrl('videos', v.id),
                        mediaKey: '/api/video/videos/${v.id}',
                        title: v.s('title'),
                        localPath: scope.downloads.localPath(Downloads.key(SavedKind.video, v.id)),
                        poster: youtubeThumb(v),
                        shareUrl: '${AppConfig.siteUrl}/media/videos/${v.id}',
                        start: widget.start,
                        aspectRatio: file.aspectRatio,
                        next: nextVideo == null ? null : VideoNext(title: nextVideo.s('title'), image: youtubeThumb(nextVideo), onPlay: () => pushReplace(context, VideoScreen(id: nextVideo.id))),
                      )
                    : v.s('videoId').isEmpty
                    ? AspectRatio(aspectRatio: 16 / 9, child: Img(youtubeThumb(v)))
                    : YoutubeBox(videoId: v.s('videoId'), thumbnail: youtubeThumb(v)),
              ),
              chips: [v.s('category'), if (pl != null) 'Series'],
              subtitle: v.s('playlist'),
              onSubtitle: pl == null ? null : () => push(context, VideoPlaylistScreen(id: pl.id)),
            ),
            InfoStrip(
              facts: [
                (icon: Icons.calendar_today_rounded, label: longDate(v.d('date') ?? v.d('createdAt'))),
                if (v.s('duration').isNotEmpty || (file?.duration ?? 0) > 0) (icon: Icons.schedule_rounded, label: v.s('duration').isNotEmpty ? v.s('duration') : formatDuration(Duration(seconds: file!.duration.round()))),
                if (v.n('views') > 0) (icon: Icons.visibility_outlined, label: '${v.n('views')} views'),
              ],
              bottom: file == null ? null : VideoDownloadAction(collection: 'videos', item: v, file: file, thumbnail: youtubeThumb(v), light: true),
              trailing: LikeShareRow(collection: 'videos', id: v.id, likes: v.n('likes'), title: v.s('title'), webPath: '/media/videos/${v.id}', compact: true),
            ),
            if (v.s('description').isNotEmpty) Panel(title: 'About this video', icon: Icons.info_outline_rounded, child: Prose(v.s('description'))),
            // Works once the owner publishes the website's rules that accept video comments.
            CommentsSection(parentPath: 'videos/${v.id}'),
            if (related.isNotEmpty)
              Panel(
                title: pl != null ? 'More in this series' : 'Related videos',
                action: pl == null
                    ? null
                    : GestureDetector(
                        onTap: () => push(context, VideoPlaylistScreen(id: pl.id)),
                        child: const Text('See all', style: TextStyle(fontSize: 12.5, color: Brand.gray)),
                      ),
                child: Column(
                  children: [
                    for (final x in related.take(6))
                      RelatedRow(
                        title: x.s('title'),
                        image: youtubeThumb(x),
                        shape: CoverShape.wide,
                        meta: shortDate(x.d('date') ?? x.d('createdAt')),
                        onTap: () => pushReplace(context, VideoScreen(id: x.id)),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            DashedButton('Browse Videos', onTap: () => go(context, '/media/videos')),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}
