import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../../data/models.dart';
import '../app_scope.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/comments.dart';
import '../widgets/now_playing_card.dart';
import '../widgets/smart_text.dart';
import 'audios_screen.dart';

/// The website's /media/audios/play/[id] page.
class AudioPlayScreen extends StatefulWidget {
  const AudioPlayScreen({super.key, required this.id, this.queue});
  final String id;
  final List<AudioItem>? queue;

  @override
  State<AudioPlayScreen> createState() => _AudioPlayScreenState();
}

class _AudioPlayScreenState extends State<AudioPlayScreen> {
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
        final items = audioItems(c);
        final audio = items.where((a) => a.id == widget.id).firstOrNull ?? widget.queue?.where((a) => a.id == widget.id).firstOrNull;
        if (audio == null) {
          return SitePage(children: [
            if (!c.has('audios'))
              const Padding(padding: EdgeInsets.all(64), child: Center(child: CircularProgressIndicator(color: Brand.gold)))
            else ...[
              const EmptyNote('Audio Not Found', icon: Icons.headphones_outlined),
              DashedButton('Browse Audio Library', onTap: () => go(context, '/media/audios')),
            ],
          ]);
        }
        final raw = c.find('audios', audio.id) ?? const <String, dynamic>{};
        final series = audio.series.isEmpty ? null : c.list('audio_series').where((s) => s.s('title') == audio.series).firstOrNull;
        final more = sortByDate(items.where((a) => a.series.isNotEmpty && a.series == audio.series && a.id != audio.id).toList(), newestFirst: false);
        final queue = widget.queue ?? (audio.series.isNotEmpty ? sortByDate(items.where((a) => a.series == audio.series).toList(), newestFirst: false) : [audio]);
        return SitePage(
          children: [
            Stack(
              children: [
                PlayBand(back: 'Back to Audios', label: 'Now Playing', onBack: () => Navigator.of(context).maybePop()),
                Padding(padding: const EdgeInsets.only(top: 76), child: NowPlayingCard(audio: audio, queue: queue)),
              ],
            ),
            LikeShareRow(collection: 'audios', id: audio.id, likes: raw.n('likes'), title: audio.title, webPath: '/media/audios/play/${audio.id}'),
            if (series != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                child: Material(
                  color: Brand.sand,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => push(context, AudioSeriesScreen(id: series.id)),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: 48, height: 48, child: Img(series.opt('cover')))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('PART OF SERIES', style: TextStyle(fontSize: 10, color: Brand.gold, fontWeight: FontWeight.w700, letterSpacing: 1.4)),
                            const SizedBox(height: 2),
                            SmartText(series.s('title'), maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Brand.brown),
                      ]),
                    ),
                  ),
                ),
              ),
            if (audio.description.isNotEmpty) ...[
              const SizedBox(height: 32),
              const SectionTitle('About this audio', divider: false),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: SmartText(audio.description, style: const TextStyle(fontSize: 15, height: 1.7, color: Brand.brown)),
              ),
            ],
            const SizedBox(height: 32),
            CommentsSection(parentPath: 'audios/${audio.id}'),
            if (more.isNotEmpty) ...[
              const SizedBox(height: 40),
              SectionTitle('More in Series', action: 'View All', onAction: series == null ? null : () => push(context, AudioSeriesScreen(id: series.id)), divider: false),
              const SizedBox(height: 12),
              for (final a in more.take(6)) AudioRow(audio: a, queue: queue),
            ],
            const SizedBox(height: 24),
            DashedButton('Browse Audio Library', onTap: () => go(context, '/media/audios')),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}
