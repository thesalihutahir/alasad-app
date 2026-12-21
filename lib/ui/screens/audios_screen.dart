import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../../data/models.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/download_button.dart';
import '../widgets/media_row.dart';
import '../widgets/smart_text.dart';
import 'audio_play_screen.dart';

const languages = ['English', 'Hausa', 'Arabic'];

/// Audios with series covers attached, newest first.
List<AudioItem> audioItems(ContentStore c) {
  final covers = {for (final s in c.list('audio_series')) s.s('title'): s.opt('cover')};
  return [
    for (final a in c.list('audios'))
      if (a.s('audioUrl').isNotEmpty) AudioItem.fromMap(a).withCover(a.opt('thumbnail') ?? covers[a.s('series')]),
  ];
}

List<AudioItem> sortByDate(List<AudioItem> list, {required bool newestFirst}) {
  final l = [...list]..sort((a, b) => (a.date ?? DateTime(0)).compareTo(b.date ?? DateTime(0)));
  return newestFirst ? l.reversed.toList() : l;
}

class AudiosScreen extends StatefulWidget {
  const AudiosScreen({super.key});
  @override
  State<AudiosScreen> createState() => _AudiosScreenState();
}

class _AudiosScreenState extends State<AudiosScreen> {
  String _q = '';
  String _lang = 'All';
  bool _newest = true;
  int _visible = 20;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['audios', 'audio_series']);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final all = audioItems(c);
        final q = _q.toLowerCase();
        final filtered = sortByDate(
          all
              .where((a) => (_lang == 'All' || a.category == _lang) && (q.isEmpty || a.title.toLowerCase().contains(q) || a.series.toLowerCase().contains(q) || a.speaker.toLowerCase().contains(q)))
              .toList(),
          newestFirst: _newest,
        );
        final series = c.list('audio_series');
        final shown = filtered.take(_visible).toList();
        return SitePage(
          onRefresh: () => c.loadAll(['audios', 'audio_series'], force: true),
          children: [
            const OfflineNote(),
            const DarkHero(
              image: 'assets/images/heroes/media-audios-hero.webp',
              badge: 'Audio Archive',
              badgeIcon: Icons.headphones_outlined,
              title: 'Audio Library',
              subtitle: 'Listen to sermons, tafsir, and educational series on the go.',
            ),
            if (series.isNotEmpty) ...[
              const SizedBox(height: 48),
              SectionTitle('Featured Series', action: 'View All', onAction: () => go(context, '/media/audios/series'), divider: false),
              const SizedBox(height: 8),
              CoverRow(
                items: [
                  for (final s in series.take(8))
                    (
                      title: s.s('title'),
                      image: s.opt('cover'),
                      count: all.where((a) => a.series == s.s('title')).length,
                      icon: Icons.queue_music_rounded,
                      onTap: () => push(context, AudioSeriesScreen(id: s.id)),
                    ),
                ],
              ),
              const SizedBox(height: 32),
              const Divider(color: Color(0xFFF3F4F6)),
            ],
            const SizedBox(height: 40),
            SearchBox(hint: 'Find an audio...', onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 28),
            FilterPills(options: const ['All', ...languages], selected: _lang, onSelected: (v) => setState(() => _lang = v)),
            const SizedBox(height: 44),
            ListHeader(title: 'Recent Uploads', newestFirst: _newest, onToggle: () => setState(() => _newest = !_newest)),
            const SizedBox(height: 20),
            if (!c.has('audios'))
              const SkeletonList()
            else if (filtered.isEmpty)
              const _NoResults(title: 'No audio tracks found')
            else ...[
              for (final a in shown) AudioRow(audio: a, queue: filtered),
              if (shown.length < filtered.length)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                        side: const BorderSide(color: Color(0xFFE5E7EB)),
                        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                      ),
                      onPressed: () => setState(() => _visible += 20),
                      child: const Text(
                        'Load More',
                        style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ShowingCount(shown.length, filtered.length, 'audios'),
            ],
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}

class AudioRow extends StatelessWidget {
  const AudioRow({super.key, required this.audio, required this.queue, this.dateStyle = 'slash'});
  final AudioItem audio;
  final List<AudioItem> queue;
  final String dateStyle;

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    final downloads = AppScope.of(context).downloads;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => MediaRow(
        title: audio.title,
        image: audio.coverUrl,
        tag: audio.category,
        size: audio.fileSize,
        date: slashDate(audio.date),
        highlight: player.current?.id == audio.id,
        onTap: () => pushFull(context, AudioPlayScreen(id: audio.id, queue: queue)),
        trailing: DownloadButton(saveKey: audio.saveKey, onStart: () => downloads.download(audio)),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
    child: Column(
      children: [
        Text(title, style: agencyStyle(22, color: Brand.lightGray)),
        const SizedBox(height: 4),
        const Text('Try clearing filters or search terms.', style: TextStyle(color: Brand.lightGray, fontSize: 13)),
      ],
    ),
  );
}

class AudioSeriesListScreen extends StatefulWidget {
  const AudioSeriesListScreen({super.key});
  @override
  State<AudioSeriesListScreen> createState() => _AudioSeriesListScreenState();
}

class _AudioSeriesListScreenState extends State<AudioSeriesListScreen> {
  String _q = '';
  String _lang = 'All';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['audios', 'audio_series']);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final all = audioItems(c);
        final q = _q.toLowerCase();
        final list = c.list('audio_series').where((s) => (_lang == 'All' || s.s('category') == _lang) && (q.isEmpty || s.s('title').toLowerCase().contains(q))).toList();
        return SitePage(
          children: [
            const OfflineNote(),
            const DarkHero(image: 'assets/images/heroes/media-audios-hero.webp', badge: 'Series', badgeIcon: Icons.queue_music_rounded, title: 'Series & Playlists'),
            const SizedBox(height: 40),
            SearchBox(hint: 'Find a series...', onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 28),
            FilterPills(options: const ['All', ...languages], selected: _lang, onSelected: (v) => setState(() => _lang = v)),
            const SizedBox(height: 32),
            if (list.isEmpty)
              const _NoResults(title: 'No series found')
            else
              for (final s in list)
                SeriesCard(
                  title: s.s('title'),
                  image: s.opt('cover'),
                  description: s.s('description'),
                  meta: '${all.where((a) => a.series == s.s('title')).length} tracks${s.s('category').isEmpty ? '' : '  ·  ${s.s('category')}'}',
                  onTap: () => push(context, AudioSeriesScreen(id: s.id)),
                ),
            const SizedBox(height: 32),
          ],
        );
      },
    );
  }
}

/// A wide series / playlist / show card with "View Series" link.
class SeriesCard extends StatelessWidget {
  const SeriesCard({super.key, required this.title, required this.image, required this.description, required this.meta, required this.onTap, this.action = 'View Series'});
  final String title;
  final String? image;
  final String description;
  final String meta;
  final VoidCallback onTap;
  final String action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFF3F4F6)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(aspectRatio: 16 / 9, child: Img(image)),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      meta.toUpperCase(),
                      style: const TextStyle(fontSize: 10.5, color: Brand.gold, fontWeight: FontWeight.w700, letterSpacing: 1.4),
                    ),
                    const SizedBox(height: 6),
                    SmartText(title, maxLines: 2, style: agencyStyle(24)),
                    if (description.isNotEmpty) ...[const SizedBox(height: 8), SmartText(description, maxLines: 2, style: const TextStyle(fontSize: 13.5, color: Brand.gray, height: 1.5))],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          action.toUpperCase(),
                          style: const TextStyle(color: Brand.brownDark, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.6),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_forward_rounded, size: 14, color: Brand.brownDark),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AudioSeriesScreen extends StatefulWidget {
  const AudioSeriesScreen({super.key, required this.id});
  final String id;
  @override
  State<AudioSeriesScreen> createState() => _AudioSeriesScreenState();
}

class _AudioSeriesScreenState extends State<AudioSeriesScreen> {
  String _q = '';
  bool _newest = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(['audios', 'audio_series']);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final c = scope.content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final s = c.find('audio_series', widget.id);
        if (s == null) {
          return SitePage(children: [c.has('audio_series') ? const EmptyNote('Series not found') : const SkeletonPage()]);
        }
        final tracks = sortByDate(audioItems(c).where((a) => a.series == s.s('title')).toList(), newestFirst: _newest);
        final q = _q.toLowerCase();
        final shown = tracks.where((a) => q.isEmpty || a.title.toLowerCase().contains(q)).toList();
        return SitePage(
          children: [
            const OfflineNote(),
            CollectionHeader(
              image: s.opt('cover'),
              eyebrow: 'Audio Series',
              title: s.s('title'),
              description: s.s('description'),
              meta: '${tracks.length} tracks${s.s('category').isEmpty ? '' : '  ·  ${s.s('category')}'}',
            ),
            PlayAllBar(items: tracks),
            const SizedBox(height: 28),
            SearchBox(hint: 'Search this series...', onChanged: (v) => setState(() => _q = v), label: false),
            const SizedBox(height: 28),
            ListHeader(title: 'Tracks', newestFirst: _newest, onToggle: () => setState(() => _newest = !_newest)),
            const SizedBox(height: 16),
            if (shown.isEmpty) const _NoResults(title: 'No Tracks Found') else for (final a in shown) AudioRow(audio: a, queue: shown),
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}

/// Brown header for a series, playlist, show or collection.
class CollectionHeader extends StatelessWidget {
  const CollectionHeader({super.key, required this.image, required this.eyebrow, required this.title, required this.description, required this.meta});
  final String? image;
  final String eyebrow;
  final String title;
  final String description;
  final String meta;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Brand.brownDark,
      child: Stack(
        children: [
          Positioned.fill(child: Opacity(opacity: 0.18, child: Img(image))),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(width: 112, height: 112, child: Img(image)),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            eyebrow.toUpperCase(),
                            style: const TextStyle(color: Brand.gold, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 2),
                          ),
                          const SizedBox(height: 6),
                          SmartText(title, maxLines: 3, style: agencyStyle(28, color: Colors.white, height: 1.05)),
                          const SizedBox(height: 8),
                          Text(meta, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  SmartText(description, maxLines: 5, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14, height: 1.55)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Play all" and "Download all" for a series.
class PlayAllBar extends StatelessWidget {
  const PlayAllBar({super.key, required this.items});
  final List<AudioItem> items;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final playable = items.where((a) => a.audioUrl.isNotEmpty).toList();
    if (playable.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder(), minimumSize: const Size.fromHeight(48)),
              onPressed: () async {
                await scope.player.playQueue(playable, 0);
                if (context.mounted && scope.player.error != null) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(scope.player.error!)));
                }
              },
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Play all', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ListenableBuilder(
              listenable: scope.downloads,
              builder: (context, _) {
                final saved = playable.where((a) => scope.downloads.localPath(a.saveKey) != null).length;
                final all = saved == playable.length;
                return OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Brand.brownDark,
                    side: BorderSide(color: all ? Brand.gold : const Color(0xFFE5E7EB)),
                    shape: const StadiumBorder(),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: all ? null : () => scope.downloads.downloadAll(playable),
                  icon: Icon(all ? Icons.download_done_rounded : Icons.download_rounded, color: all ? Brand.gold : Brand.brownDark),
                  label: Text(all ? 'All saved' : (saved == 0 ? 'Download all' : 'Download $saved/${playable.length}'), style: const TextStyle(fontWeight: FontWeight.w700)),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
