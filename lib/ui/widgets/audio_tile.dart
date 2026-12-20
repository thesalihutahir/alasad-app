import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../app_scope.dart';
import '../format.dart';
import '../screens/player_screen.dart';
import '../theme.dart';
import 'cover.dart';
import 'download_button.dart';
import 'smart_text.dart';

class AudioTile extends StatelessWidget {
  const AudioTile({super.key, required this.audio, required this.queue, required this.index, this.leadingNumber});

  final AudioItem audio;
  final List<AudioItem> queue;
  final int index;
  final int? leadingNumber;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final meta = [
      if (audio.category.isNotEmpty) audio.category,
      if (audio.date != null) shortDate(audio.date),
      if (audio.fileSize.isNotEmpty) audio.fileSize,
    ].join('  ·  ');
    return ListenableBuilder(
      listenable: scope.player,
      builder: (context, _) {
        final isCurrent = scope.player.current?.id == audio.id;
        return InkWell(
          onTap: () async {
            await scope.player.playQueue(queue, index);
            if (!context.mounted) return;
            final err = scope.player.error;
            if (err != null) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
            } else {
              Navigator.of(context).push(PlayerScreen.route());
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
            child: Row(
              children: [
                if (leadingNumber != null)
                  SizedBox(
                    width: 28,
                    child: Text('$leadingNumber', style: Theme.of(context).textTheme.bodySmall),
                  ),
                Cover(url: audio.coverUrl, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SmartText(
                        audio.title,
                        maxLines: 2,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: isCurrent ? Brand.gold : Brand.brownDark,
                            ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ],
                  ),
                ),
                DownloadButton(audio: audio),
              ],
            ),
          ),
        );
      },
    );
  }
}
