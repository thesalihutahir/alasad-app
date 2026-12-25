import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/media_row.dart';
import 'audios_screen.dart';
import 'ebooks_screen.dart';
import 'podcasts_screen.dart';
import 'video_screen.dart';

/// Searches everything the app has loaded, so it also works offline.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';

  static const _collections = ['audios', 'audio_series', 'podcasts', 'videos', 'ebooks'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(_collections);
  }

  bool _match(Doc d, List<String> fields) {
    final q = _q.toLowerCase();
    return fields.any((f) => d.s(f).toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final active = _q.trim().length >= 2;
        final audios = active ? audioItems(c).where((a) => '${a.title} ${a.speaker} ${a.series}'.toLowerCase().contains(_q.toLowerCase())).take(15).toList() : const [];
        final pods = active ? c.list('podcasts').where((d) => _match(d, ['title', 'show', 'description'])).take(10).toList() : const <Doc>[];
        final vids = active ? c.list('videos').where((d) => _match(d, ['title', 'playlist', 'description'])).take(10).toList() : const <Doc>[];
        final books = active ? c.list('ebooks').where((d) => _match(d, ['title', 'author', 'collection'])).take(10).toList() : const <Doc>[];
        final total = audios.length + pods.length + vids.length + books.length;
        Widget group(String title, List<Widget> rows) => rows.isEmpty
            ? const SizedBox.shrink()
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const SizedBox(height: 28), SectionTitle(title, divider: false, size: 22), const SizedBox(height: 10), ...rows]);
        return SitePage(
          children: [
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text('Search', style: agencyStyle(36)),
            ),
            const SizedBox(height: 16),
            SearchBox(hint: 'Audios, podcasts, videos, books...', onChanged: (v) => setState(() => _q = v), label: false),
            if (!active)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Type at least 2 letters.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Brand.lightGray),
                ),
              )
            else if (total == 0)
              const EmptyNote('No results', icon: Icons.search_off_rounded)
            else ...[
              group('Audios', [
                for (final a in audios) AudioRow(audio: a, queue: [a]),
              ]),
              group('Podcasts', [for (final p in pods) EpisodeRow(ep: p)]),
              group('Videos', [
                for (final v in vids)
                  MediaRow(
                    title: v.s('title'),
                    image: youtubeThumb(v),
                    wideThumb: true,
                    tag: v.s('category'),
                    date: slashDate(v.d('date')),
                    onTap: () => push(context, VideoScreen(id: v.id)),
                  ),
              ]),
              group('eBooks', [
                for (final b in books)
                  MediaRow(
                    title: b.s('title'),
                    image: b.opt('coverUrl'),
                    tag: b.s('language'),
                    subtitle: b.s('author'),
                    onTap: () => push(context, EbookScreen(id: b.id)),
                  ),
              ]),
            ],
            const SizedBox(height: 40),
          ],
        );
      },
    );
  }
}
