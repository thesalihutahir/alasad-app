import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../screens/player_screen.dart';
import '../theme.dart';
import 'cover.dart';
import 'smart_text.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final a = player.current;
        if (a == null) return const SizedBox.shrink();
        return Material(
          color: Colors.white,
          child: InkWell(
            onTap: () => Navigator.of(context).push(PlayerScreen.route()),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StreamBuilder<Duration>(
                  stream: player.player.positionStream,
                  builder: (context, snap) {
                    final d = player.player.duration?.inMilliseconds ?? 0;
                    final p = snap.data?.inMilliseconds ?? 0;
                    return LinearProgressIndicator(
                      value: d > 0 ? (p / d).clamp(0, 1).toDouble() : 0,
                      minHeight: 2,
                      color: Brand.gold,
                      backgroundColor: Brand.line,
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Cover(url: a.coverUrl, size: 40, radius: 8),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SmartText(a.title, maxLines: 1, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14)),
                            if (a.speaker.isNotEmpty)
                              Text(a.speaker, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                      IconButton(
                        iconSize: 32,
                        color: Brand.brownDark,
                        icon: Icon(player.player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                        onPressed: player.toggle,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
