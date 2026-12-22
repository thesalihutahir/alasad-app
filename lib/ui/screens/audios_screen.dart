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
import '../widgets/kit.dart';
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
            const SizedBox(height: 24),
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
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Reveal(
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(aspectRatio: 16 / 9, child: Img(image)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meta.toUpperCase(),
                        style: const TextStyle(fontSize: 9.5, color: Brand.gold, fontWeight: FontWeight.w700, letterSpacing: 1.2),
                      ),
                      const SizedBox(height: 3),
                      SmartText(title, maxLines: 2, style: agencyStyle(21)),
                      if (description.isNotEmpty) ...[const SizedBox(height: 4), SmartText(description, maxLines: 2, style: const TextStyle(fontSize: 13, color: Brand.gray, height: 1.45))],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            action,
                            style: const TextStyle(color: Brand.brownDark, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_forward_rounded, size: 15, color: Brand.gold),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
              actions: PlayAllBar(items: tracks),
            ),
            const SizedBox(height: 20),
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

/// Dark header card for a series, playlist, show, collection or album (website: DetailHeader).
class CollectionHeader extends StatelessWidget {
  const CollectionHeader({super.key, required this.image, required this.eyebrow, required this.title, required this.description, required this.meta, this.actions});
  final String? image;
  final String eyebrow;
  final String title;
  final String description;
  final String meta;

  /// Buttons inside the card, under the text (e.g. Play all | Download all).
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    return DetailHeader(
      title: title,
      cover: image,
      chips: [eyebrow],
      meta: meta,
      onBack: Navigator.of(context).canPop() ? () => Navigator.of(context).maybePop() : null,
      child: (description.isEmpty && actions == null)
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (description.isNotEmpty)
                  SmartText(
                    description,
                    maxLines: 4,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13.5, height: 1.55),
                  ),
                if (description.isNotEmpty && actions != null) const SizedBox(height: 16),
                ?actions,
              ],
            ),
    );
  }
}

/// "Play all" and "Download all" for a series, made for the dark header.
class PlayAllBar extends StatelessWidget {
  const PlayAllBar({super.key, required this.items});
  final List<AudioItem> items;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final playable = items.where((a) => a.audioUrl.isNotEmpty).toList();
    if (playable.isEmpty) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: scope.downloads,
      builder: (context, _) {
        final saved = playable.where((a) => scope.downloads.localPath(a.saveKey) != null).length;
        final all = saved == playable.length;
        return ActionPair(
          PrimaryAction(
            label: 'Play all',
            icon: Icons.play_arrow_rounded,
            onTap: () async {
              await scope.player.playQueue(playable, 0);
              if (context.mounted && scope.player.error != null) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(scope.player.error!)));
              }
            },
          ),
          SecondaryAction(
            label: all ? 'All saved' : (saved == 0 ? 'Download all' : 'Saved $saved/${playable.length}'),
            icon: all ? Icons.download_done_rounded : Icons.download_rounded,
            active: all,
            onTap: all ? null : () => scope.downloads.downloadAll(playable),
          ),
        );
      },
    );
  }
}
