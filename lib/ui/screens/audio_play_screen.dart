import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../../data/models.dart';
import '../app_scope.dart';
import '../theme.dart';
import 'audios_screen.dart';
import 'player_screen.dart';

/// The website's /media/audios/play/[id] page as a full-screen player.
class AudioPlayScreen extends StatefulWidget {
  const AudioPlayScreen({super.key, required this.id, this.queue, this.item});
  final String id;
  final List<AudioItem>? queue;

  /// Used when the audio isn't in the loaded list (e.g. a saved file).
  final AudioItem? item;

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
        final audio = items.where((a) => a.id == widget.id).firstOrNull ?? widget.queue?.where((a) => a.id == widget.id).firstOrNull ?? widget.item;
        if (audio == null) {
          return Scaffold(
            backgroundColor: Brand.brownDark,
            appBar: AppBar(backgroundColor: Brand.brownDark, foregroundColor: Colors.white),
            body: Center(
              child: c.has('audios')
                  ? const Text('Audio Not Found', style: TextStyle(color: Colors.white70))
                  : const CircularProgressIndicator(color: Brand.gold),
            ),
          );
        }
        final raw = c.find('audios', audio.id) ?? const <String, dynamic>{};
        final queue = widget.queue ??
            (audio.series.isNotEmpty ? sortByDate(items.where((a) => a.series == audio.series).toList(), newestFirst: false) : [audio]);
        return PlayerView(
          audio: audio,
          queue: queue,
          description: raw.s('description').isNotEmpty ? raw.s('description') : audio.description,
          commentsPath: audio.source == 'audios' ? 'audios/${audio.id}' : 'podcasts/${audio.id}',
        );
      },
    );
  }
}
