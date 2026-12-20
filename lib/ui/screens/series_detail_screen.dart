import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../services/downloads.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/audio_tile.dart';
import '../widgets/cover.dart';
import '../widgets/mini_player.dart';
import '../widgets/smart_text.dart';
import 'player_screen.dart';

class SeriesDetailScreen extends StatelessWidget {
  const SeriesDetailScreen({super.key, required this.series});

  final AudioSeries series;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final items = scope.catalog.audiosInSeries(series.title);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Cover(url: series.cover, size: 112, radius: 16),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SmartText(series.title, maxLines: 3, style: text.headlineSmall),
                          const SizedBox(height: 6),
                          Text('${items.length} ${items.length == 1 ? 'audio' : 'audios'}${series.category.isNotEmpty ? '  ·  ${series.category}' : ''}', style: text.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                if (series.description.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SmartText(series.description, maxLines: 4, style: text.bodyMedium?.copyWith(height: 1.45)),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Brand.gold, minimumSize: const Size.fromHeight(46)),
                        onPressed: items.isEmpty
                            ? null
                            : () async {
                                await scope.player.playQueue(items, 0);
                                if (context.mounted && scope.player.error == null) {
                                  Navigator.of(context).push(PlayerScreen.route());
                                }
                              },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play all'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ListenableBuilder(
                        listenable: scope.downloads,
                        builder: (context, _) {
                          final missing = items.where((a) => scope.downloads.stateOf(a.id) == DownloadState.none || scope.downloads.stateOf(a.id) == DownloadState.failed).toList();
                          final allSaved = items.every((a) => scope.downloads.stateOf(a.id) == DownloadState.done);
                          return OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Brand.brownDark,
                              side: const BorderSide(color: Brand.line),
                              minimumSize: const Size.fromHeight(46),
                            ),
                            onPressed: missing.isEmpty ? null : () => scope.downloads.downloadAll(missing),
                            icon: Icon(allSaved ? Icons.download_done_rounded : Icons.download_rounded),
                            label: Text(allSaved ? 'All saved' : (missing.isEmpty ? 'Downloading' : 'Download all')),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(),
          for (var i = 0; i < items.length; i++) ...[
            AudioTile(audio: items[i], queue: items, index: i, leadingNumber: i + 1),
            if (i < items.length - 1) const Divider(indent: 110),
          ],
        ],
      ),
    );
  }
}
