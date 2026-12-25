import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../app_scope.dart';
import '../screens/audio_play_screen.dart';
import '../site.dart';
import '../theme.dart';
import 'kit.dart';
import 'media_row.dart';
import 'smart_text.dart';

/// Floating card above the nav bar while something is playing.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).player;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final a = p.current;
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: a == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: Colors.white,
                    elevation: 8,
                    shadowColor: Brand.brownDark.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => openPlayer(context, a),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 9, 6, 7),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(width: 44, height: 44, child: Img(a.coverUrl)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      SmartText(
                                        a.title,
                                        maxLines: 1,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Brand.brownDark),
                                      ),
                                      Row(
                                        children: [
                                          StreamBuilder<bool>(
                                            stream: p.player.playingStream,
                                            builder: (context, s) => EqualizerBars(playing: (s.data ?? false) && !reduceMotion(context), color: Brand.gold, height: 9),
                                          ),
                                          const SizedBox(width: 6),
                                          const Text('Now playing', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Brand.gold)),
                                          if ((a.series.isNotEmpty ? a.series : a.speaker).isNotEmpty)
                                            Expanded(
                                              child: Text(
                                                ' · ${a.series.isNotEmpty ? a.series : a.speaker}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 11.5, color: Brand.muted),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                StreamBuilder<PlayerState>(
                                  stream: p.player.playerStateStream,
                                  builder: (context, snap) {
                                    final playing = snap.data?.playing ?? false;
                                    return Material(
                                      color: Brand.gold,
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: p.toggle,
                                        child: SizedBox(width: 40, height: 40, child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 24)),
                                      ),
                                    );
                                  },
                                ),
                                IconButton(
                                  onPressed: p.player.hasNext ? p.next : null,
                                  icon: const Icon(Icons.skip_next_rounded, color: Brand.brownDark),
                                ),
                              ],
                            ),
                          ),
                          StreamBuilder<Duration>(
                            stream: p.player.positionStream,
                            builder: (context, snap) {
                              final d = p.player.duration?.inMilliseconds ?? 0;
                              final v = d > 0 ? ((snap.data?.inMilliseconds ?? 0) / d).clamp(0.0, 1.0) : 0.0;
                              return LinearProgressIndicator(value: v, minHeight: 2.5, color: Brand.gold, backgroundColor: Brand.beige);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
