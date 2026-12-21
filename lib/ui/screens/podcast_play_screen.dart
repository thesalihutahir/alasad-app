import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../../services/downloads.dart';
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

/// The website's /media/podcasts/play/[id] page: YouTube video when there is
/// one, plus the audio version that can be saved for offline listening.
class PodcastPlayScreen extends StatefulWidget {
  const PodcastPlayScreen({super.key, required this.id});
  final String id;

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
        final video = ep.s('videoId');
        return SitePage(
          children: [
            Stack(
              children: [
                PlayBand(back: 'Back to Podcasts', label: video.isNotEmpty ? 'Now Watching' : 'Now Playing', onBack: () => Navigator.of(context).maybePop()),
                Padding(
                  padding: const EdgeInsets.only(top: 76),
                  child: video.isNotEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: YoutubeBox(videoId: video, thumbnail: youtubeThumb(ep)),
                        )
                      : (audio != null ? NowPlayingCard(audio: audio, queue: queue.isEmpty ? [audio] : queue) : const SizedBox.shrink()),
                ),
              ],
            ),
            if (video.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (ep.s('category').isNotEmpty) Tag(ep.s('category')),
                        Text(longDate(ep.d('date') ?? ep.d('createdAt')), style: const TextStyle(fontSize: 12, color: Brand.lightGray)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SmartText(ep.s('title'), style: agencyStyle(28)),
                    if (ep.s('show').isNotEmpty) ...[const SizedBox(height: 4), Text(ep.s('show'), style: const TextStyle(color: Brand.gray, fontSize: 13.5))],
                  ],
                ),
              ),
              if (audio != null) ...[
                const SizedBox(height: 24),
                const SectionTitle('Listen to the audio', subtitle: 'Save it to listen offline.', divider: false, size: 22),
                const SizedBox(height: 12),
                NowPlayingCard(audio: audio, queue: queue.isEmpty ? [audio] : queue),
              ],
            ],
            LikeShareRow(collection: 'podcasts', id: ep.id, likes: ep.n('likes'), title: ep.s('title'), webPath: '/media/podcasts/play/${ep.id}'),
            if (show != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                child: Material(
                  color: Brand.sand,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => push(context, PodcastShowScreen(id: show.id)),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(width: 48, height: 48, child: Img(show.opt('cover'))),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'FROM THE SHOW',
                                  style: TextStyle(fontSize: 10, color: Brand.gold, fontWeight: FontWeight.w700, letterSpacing: 1.4),
                                ),
                                const SizedBox(height: 2),
                                SmartText(
                                  show.s('title'),
                                  maxLines: 1,
                                  style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Brand.brown),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (ep.s('description').isNotEmpty) ...[
              const SizedBox(height: 32),
              const SectionTitle('About this episode', divider: false),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: SmartText(ep.s('description'), style: const TextStyle(fontSize: 15, height: 1.7, color: Brand.brown)),
              ),
            ],
            const SizedBox(height: 32),
            CommentsSection(parentPath: 'podcasts/${ep.id}'),
            if (more.isNotEmpty) ...[const SizedBox(height: 40), const SectionTitle('More Episodes', divider: false), const SizedBox(height: 12), for (final e in more.take(6)) EpisodeRow(ep: e)],
            const SizedBox(height: 24),
            DashedButton('Browse Podcasts', onTap: () => go(context, '/media/podcasts')),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}
