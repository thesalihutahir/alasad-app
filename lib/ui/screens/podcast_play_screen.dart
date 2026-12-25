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
import '../widgets/comments.dart';
import '../widgets/download_button.dart';
import '../widgets/kit.dart';
import '../widgets/now_playing_card.dart';
import '../widgets/aef_video_player.dart';
import '../widgets/youtube_box.dart';
import 'audio_play_screen.dart';
import 'podcasts_screen.dart';

/// The website's /media/podcasts/play/[id] page: YouTube video when there is
/// one, plus the audio version that can be saved for offline listening.
class PodcastPlayScreen extends StatefulWidget {
  const PodcastPlayScreen({super.key, required this.id, this.start = 0});
  final String id;

  /// Seconds to start the video from (a shared ?t= link).
  final int start;

  @override
  State<PodcastPlayScreen> createState() => _PodcastPlayScreenState();
}

class _PodcastPlayScreenState extends State<PodcastPlayScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['podcasts', 'podcast_shows']);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final saved = AppScope.of(context).downloads.savedOf(SavedKind.podcast).where((s) => s.id == widget.id).firstOrNull;
        final Doc? ep =
            c.find('podcasts', widget.id) ??
            (saved == null
                ? null
                : {
                    'id': widget.id,
                    'title': saved.audio.title,
                    'audioUrl': saved.audio.audioUrl,
                    'show': saved.audio.series,
                    'category': saved.audio.category,
                    'description': saved.audio.description,
                    'thumbnail': saved.audio.coverUrl,
                    'date': saved.audio.date?.toIso8601String(),
                  });
        if (ep == null) {
          return SitePage(
            children: [
              if (!c.has('podcasts'))
                const SkeletonPage()
              else ...[
                const EmptyNote('Episode Not Found', icon: Icons.mic_none_rounded),
                DashedButton('Browse Podcasts', onTap: () => go(context, '/media/podcasts')),
              ],
            ],
          );
        }
        final audio = episodeAudio(ep);
        final show = c.list('podcast_shows').where((s) => inShow(ep, s)).firstOrNull;
        final more = byDate(c.list('podcasts').where((e) => e.id != ep.id && show != null && inShow(e, show)).toList(), newestFirst: true);
        final queue = [for (final e in byDate(c.list('podcasts').where((e) => show != null && inShow(e, show)).toList(), newestFirst: true)) ?episodeAudio(e)];
        final file = videoFileOf(ep);
        final inShowOrder = show == null ? <Doc>[] : byDate(c.list('podcasts').where((e) => inShow(e, show)).toList(), newestFirst: false);
        final epAt = inShowOrder.indexWhere((e) => e.id == ep.id);
        final nextEp = epAt >= 0 && epAt < inShowOrder.length - 1 ? inShowOrder[epAt + 1] : null;
        final video = ep.s('videoId');
        final watch = file != null || video.isNotEmpty;
        final fullQueue = queue.isEmpty && audio != null ? [audio] : queue;
        void listen() => pushFull(context, AudioPlayScreen(id: audio!.id, item: audio, queue: fullQueue));
        return SitePage(
          children: [
            DetailHeader(
              title: ep.s('title'),
              cover: watch ? null : (ep.opt('thumbnail') ?? show?.opt('cover')),
              backdrop: watch ? youtubeThumb(ep) : null,
              shape: watch ? CoverShape.none : CoverShape.square,
              backLabel: 'Podcasts',
              titleAbove: watch,
              onBack: () => Navigator.of(context).maybePop(),
              top: file != null
                  ? AefVideoPlayer(
                      key: ValueKey(ep.id),
                      url: videoFileUrl('podcasts', ep.id),
                      mediaKey: '/api/video/podcasts/${ep.id}',
                      title: ep.s('title'),
                      localPath: AppScope.of(context).downloads.localPath(Downloads.key(SavedKind.video, ep.id)),
                      poster: youtubeThumb(ep) ?? show?.opt('cover'),
                      shareUrl: '${AppConfig.siteUrl}/media/podcasts/play/${ep.id}',
                      start: widget.start,
                      aspectRatio: file.aspectRatio,
                      next: nextEp == null ? null : VideoNext(title: nextEp.s('title'), image: youtubeThumb(nextEp) ?? show?.opt('cover'), onPlay: () => pushReplace(context, PodcastPlayScreen(id: nextEp.id))),
                    )
                  : video.isEmpty
                  ? null
                  : ClipRRect(borderRadius: BorderRadius.circular(16), child: YoutubeBox(videoId: video, thumbnail: youtubeThumb(ep))),
              chips: watch ? [ep.s('category'), 'Podcast'] : ['Podcast', ep.s('category')],
              subtitle: ep.s('show'),
              onSubtitle: show == null ? null : () => push(context, PodcastShowScreen(id: show.id)),
              meta: watch ? null : longDate(ep.d('date') ?? ep.d('createdAt')),
              child: watch
                  ? null
                  : audio == null || audio.audioUrl.isEmpty
                  ? (file == null ? null : VideoDownloadAction(collection: 'podcasts', item: ep, file: file, thumbnail: youtubeThumb(ep) ?? show?.opt('cover')))
                  : Column(
                      children: [
                        ActionPair(
                          PrimaryAction(label: watch ? 'Listen only' : 'Play episode', icon: Icons.play_arrow_rounded, onTap: listen),
                          DownloadAction(saveKey: audio.saveKey, onStart: () => AppScope.of(context).downloads.download(audio), label: file != null ? 'Audio' : 'Download'),
                        ),
                        if (file != null) ...[
                          const SizedBox(height: 10),
                          VideoDownloadAction(collection: 'podcasts', item: ep, file: file, thumbnail: youtubeThumb(ep) ?? show?.opt('cover')),
                        ],
                      ],
                    ),
            ),
            InfoStrip(
              bottom: !watch
                  ? null
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (audio != null && audio.audioUrl.isNotEmpty) ...[
                          _LightPill(icon: Icons.headphones_rounded, label: 'Listen only', onTap: listen),
                          DownloadButton(saveKey: audio.saveKey, onStart: () => AppScope.of(context).downloads.download(audio), label: 'Audio'),
                        ],
                        if (file != null) VideoDownloadAction(collection: 'podcasts', item: ep, file: file, thumbnail: youtubeThumb(ep) ?? show?.opt('cover'), light: true),
                      ],
                    ),
              facts: [
                if (watch) (icon: Icons.calendar_today_rounded, label: longDate(ep.d('date') ?? ep.d('createdAt'))),
                if (ep.s('duration').isNotEmpty || (file?.duration ?? 0) > 0) (icon: Icons.schedule_rounded, label: ep.s('duration').isNotEmpty ? ep.s('duration') : formatDuration(Duration(seconds: file!.duration.round()))),
                if (ep.s('episodeNumber').isNotEmpty) (icon: Icons.tag_rounded, label: 'Episode ${ep.s('episodeNumber')}'),
              ],
              trailing: LikeShareRow(collection: 'podcasts', id: ep.id, likes: ep.n('likes'), title: ep.s('title'), webPath: '/media/podcasts/play/${ep.id}', compact: true),
            ),
            if (ep.s('description').isNotEmpty) Panel(title: 'About this episode', icon: Icons.info_outline_rounded, child: Prose(ep.s('description'))),
            if (show != null)
              Panel(
                title: 'From the show',
                child: RelatedRow(
                  title: show.s('title'),
                  image: show.opt('cover'),
                  meta: show.s('host'),
                  onTap: () => push(context, PodcastShowScreen(id: show.id)),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Brand.brown),
                ),
              ),
            CommentsSection(parentPath: 'podcasts/${ep.id}'),
            if (more.isNotEmpty)
              Panel(
                title: 'More episodes',
                child: Column(
                  children: [
                    for (final e in more.take(6))
                      RelatedRow(
                        title: e.s('title'),
                        image: hasVideo(e) ? youtubeThumb(e) ?? show?.opt('cover') : (e.opt('thumbnail') ?? show?.opt('cover')),
                        shape: hasVideo(e) ? CoverShape.wide : CoverShape.square,
                        meta: shortDate(e.d('date') ?? e.d('createdAt')),
                        onTap: () => pushReplace(context, PodcastPlayScreen(id: e.id)),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            DashedButton('Browse Podcasts', onTap: () => go(context, '/media/podcasts')),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}

class _LightPill extends StatelessWidget {
  const _LightPill({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Brand.sand,
    borderRadius: BorderRadius.circular(30),
    child: InkWell(
      borderRadius: BorderRadius.circular(30),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: Brand.brownDark),
            const SizedBox(width: 7),
            Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.brownDark)),
          ],
        ),
      ),
    ),
  );
}
