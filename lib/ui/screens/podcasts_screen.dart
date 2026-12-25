import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';

import '../../data/content.dart';
import '../../data/models.dart';
import '../../data/video_file.dart';
import '../../services/video_cover.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/download_button.dart';
import '../widgets/media_row.dart';
import 'audios_screen.dart';
import 'podcast_play_screen.dart';

String? youtubeThumb(Doc d) {
  final t = d.opt('thumbnail');
  if (t != null) return t;
  // Uploaded video without a cover: a frame from the video (made on the phone).
  if (videoFileOf(d) != null && d.id.isNotEmpty) return VideoCovers.token(d.s('_col').isEmpty ? (d.containsKey('show') || d.containsKey('showId') ? 'podcasts' : 'videos') : d.s('_col'), d.id);
  final v = d.s('videoId');
  return v.isEmpty ? null : 'https://img.youtube.com/vi/$v/hqdefault.jpg';
}

bool inShow(Doc ep, Doc show) => ep.s('show') == show.s('title') || ep.s('showId') == show.id;
bool inPlaylist(Doc v, Doc pl) => v.s('playlist') == pl.s('title') || v.s('playlistId') == pl.id;

List<Doc> byDate(List<Doc> list, {required bool newestFirst}) {
  DateTime key(Doc d) => d.d('date') ?? d.d('createdAt') ?? DateTime(0);
  final l = [...list]..sort((a, b) => key(a).compareTo(key(b)));
  return newestFirst ? l.reversed.toList() : l;
}

/// Podcast episode as a playable/downloadable audio (when it has an audio file).
AudioItem? episodeAudio(Doc ep) => ep.s('audioUrl').isEmpty ? null : AudioItem.fromPodcast(ep).withCover(webCover(youtubeThumb(ep)));

/// A cover the media notification can load (not a frame made on the phone).
String? webCover(String? c) => c == null || c.startsWith('frame:') ? null : c;

class EpisodeRow extends StatelessWidget {
  const EpisodeRow({super.key, required this.ep});
  final Doc ep;

  @override
  Widget build(BuildContext context) {
    final audio = episodeAudio(ep);
    final downloads = AppScope.of(context).downloads;
    return MediaRow(
      title: ep.s('title'),
      image: youtubeThumb(ep),
      wideThumb: true,
      tag: ep.s('category'),
      date: slashDate(ep.d('date') ?? ep.d('createdAt')),
      subtitle: ep.s('show').isEmpty ? null : ep.s('show'),
      playingId: audio?.id,
      onTap: () => push(context, PodcastPlayScreen(id: ep.id)),
      trailing: audio == null ? const Icon(Icons.play_circle_outline_rounded, color: Brand.gold, size: 30) : DownloadButton(saveKey: audio.saveKey, onStart: () => downloads.download(audio)),
    );
  }
}

class PodcastsScreen extends StatefulWidget {
  const PodcastsScreen({super.key});
  @override
  State<PodcastsScreen> createState() => _PodcastsScreenState();
}

class _PodcastsScreenState extends State<PodcastsScreen> {
  String _q = '';
  String _lang = 'All Episodes';
  bool _newest = true;
  int _visible = 20;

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
        final eps = c.list('podcasts');
        final shows = c.list('podcast_shows');
        final q = _q.toLowerCase();
        final filtered = byDate(
          eps.where((e) => (_lang == 'All Episodes' || e.s('category') == _lang) && (q.isEmpty || e.s('title').toLowerCase().contains(q) || e.s('show').toLowerCase().contains(q))).toList(),
          newestFirst: _newest,
        );
        final shown = filtered.take(_visible).toList();
        return SitePage(
          onRefresh: () => c.loadAll(['podcasts', 'podcast_shows'], force: true),
          children: [
            const OfflineNote(),
            const DarkHero(
              image: 'assets/images/heroes/media-podcasts-hero.webp',
              badge: 'Podcasts',
              badgeIcon: Icons.mic_none_rounded,
              title: 'Podcast Library',
              subtitle: 'Series, discussions, and reflections, curated by language and theme.',
            ),
            if (shows.isNotEmpty) ...[
              const SizedBox(height: 48),
              SectionTitle('Featured Shows', action: 'View All', onAction: () => go(context, '/media/podcasts/shows'), divider: false),
              const SizedBox(height: 8),
              CoverRow(
                items: [
                  for (final s in shows.take(8))
                    (title: s.s('title'), image: s.opt('cover'), count: eps.where((e) => inShow(e, s)).length, icon: Icons.mic_none_rounded, onTap: () => push(context, PodcastShowScreen(id: s.id))),
                ],
              ),
              const SizedBox(height: 32),
              const Divider(color: Color(0xFFF3F4F6)),
            ],
            const SizedBox(height: 40),
            SearchBox(hint: 'Find an episode...', onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 28),
            FilterPills(options: const ['All Episodes', ...languages], selected: _lang, onSelected: (v) => setState(() => _lang = v)),
            const SizedBox(height: 44),
            ListHeader(title: 'Recent Episodes', newestFirst: _newest, onToggle: () => setState(() => _newest = !_newest)),
            const SizedBox(height: 20),
            if (!c.has('podcasts'))
              const SkeletonList(wide: true)
            else if (filtered.isEmpty)
              const EmptyNote('No episodes found', icon: Icons.mic_none_rounded)
            else ...[
              for (final e in shown) EpisodeRow(ep: e),
              if (shown.length < filtered.length) LoadMore(onTap: () => setState(() => _visible += 20)),
              ShowingCount(shown.length, filtered.length, 'episodes'),
            ],
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}

class LoadMore extends StatelessWidget {
  const LoadMore({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.only(top: 16),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          side: const BorderSide(color: Color(0xFFE5E7EB)),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
        ),
        onPressed: onTap,
        child: const Text(
          'Load More',
          style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700),
        ),
      ),
    ),
  );
}

class PodcastShowsScreen extends StatefulWidget {
  const PodcastShowsScreen({super.key});
  @override
  State<PodcastShowsScreen> createState() => _PodcastShowsScreenState();
}

class _PodcastShowsScreenState extends State<PodcastShowsScreen> {
  String _lang = 'All';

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
        final eps = c.list('podcasts');
        final list = c.list('podcast_shows').where((s) => _lang == 'All' || s.s('category') == _lang).toList();
        return SitePage(
          children: [
            const OfflineNote(),
            const DarkHero(image: 'assets/images/heroes/media-podcasts-hero.webp', badge: 'Shows', badgeIcon: Icons.mic_none_rounded, title: 'Podcast Shows'),
            const SizedBox(height: 32),
            FilterPills(options: const ['All', ...languages], selected: _lang, onSelected: (v) => setState(() => _lang = v)),
            const SizedBox(height: 32),
            if (list.isEmpty)
              const EmptyNote('No shows found', icon: Icons.mic_none_rounded)
            else
              for (final s in list)
                SeriesCard(
                  title: s.s('title'),
                  image: s.opt('cover'),
                  description: s.s('description'),
                  meta: '${eps.where((e) => inShow(e, s)).length} episodes${s.s('host').isEmpty ? '' : '  ·  ${s.s('host')}'}',
                  action: 'View Show',
                  onTap: () => push(context, PodcastShowScreen(id: s.id)),
                ),
            const SizedBox(height: 32),
          ],
        );
      },
    );
  }
}

class PodcastShowScreen extends StatefulWidget {
  const PodcastShowScreen({super.key, required this.id});
  final String id;
  @override
  State<PodcastShowScreen> createState() => _PodcastShowScreenState();
}

class _PodcastShowScreenState extends State<PodcastShowScreen> {
  bool _newest = true;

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
        final s = c.find('podcast_shows', widget.id);
        if (s == null) return SitePage(children: [const EmptyNote('Show not found')]);
        final eps = byDate(c.list('podcasts').where((e) => inShow(e, s)).toList(), newestFirst: _newest);
        final audios = [for (final e in eps) ?episodeAudio(e)];
        return SitePage(
          children: [
            const OfflineNote(),
            CollectionHeader(
              image: s.opt('cover'),
              eyebrow: 'Podcast Show',
              title: s.s('title'),
              description: s.s('description'),
              meta: '${trN(eps.length, 'episodes')}${s.s('host').isEmpty ? '' : '  ·  ${s.s('host')}'}',
              actions: audios.isEmpty ? null : PlayAllBar(items: audios),
            ),
            const SizedBox(height: 24),
            ListHeader(title: 'Episodes', newestFirst: _newest, onToggle: () => setState(() => _newest = !_newest)),
            const SizedBox(height: 16),
            if (eps.isEmpty) const EmptyNote('No episodes yet') else for (final e in eps) EpisodeRow(ep: e),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}
