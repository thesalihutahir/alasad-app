import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/cover.dart';
import '../widgets/download_button.dart';
import '../widgets/smart_text.dart';

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  static Route<void> route() => MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PlayerScreen());

  static const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).player;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30), onPressed: () => Navigator.pop(context)),
        title: Text('Now playing', style: text.bodySmall),
        centerTitle: true,
      ),
      body: ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final a = p.current;
          if (a == null) return const Center(child: Text('Nothing is playing.'));
          final player = p.player;
          return SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final art = (box.maxWidth - 64).clamp(160.0, 340.0);
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
                  child: Column(
                    children: [
                      Cover(url: a.coverUrl, size: art, radius: 22),
                      const SizedBox(height: 28),
                      SmartText(a.title, textAlign: TextAlign.center, maxLines: 3, style: text.titleMedium?.copyWith(fontSize: 18, height: 1.3)),
                      const SizedBox(height: 6),
                      Text(
                        [if (a.speaker.isNotEmpty) a.speaker, if (a.series.isNotEmpty) a.series].join('  ·  '),
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: 20),
                      StreamBuilder<Duration>(
                        stream: player.positionStream,
                        builder: (context, snap) {
                          final dur = player.duration ?? Duration.zero;
                          var pos = snap.data ?? Duration.zero;
                          if (pos > dur) pos = dur;
                          return Column(
                            children: [
                              Slider(
                                value: pos.inMilliseconds.toDouble(),
                                max: dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1,
                                onChanged: dur.inMilliseconds > 0 ? (v) => player.seek(Duration(milliseconds: v.round())) : null,
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(formatDuration(pos), style: text.labelSmall),
                                    Text(formatDuration(dur), style: text.labelSmall),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            iconSize: 30,
                            color: Brand.brownDark,
                            onPressed: player.hasPrevious ? player.seekToPrevious : null,
                            icon: const Icon(Icons.skip_previous_rounded),
                          ),
                          IconButton(
                            iconSize: 30,
                            color: Brand.brownDark,
                            tooltip: 'Back 15 seconds',
                            onPressed: () => p.skip(const Duration(seconds: -15)),
                            icon: const Icon(Icons.replay_10_rounded),
                          ),
                          StreamBuilder<PlayerState>(
                            stream: player.playerStateStream,
                            builder: (context, snap) {
                              final st = snap.data;
                              final busy = st?.processingState == ProcessingState.loading || st?.processingState == ProcessingState.buffering;
                              return SizedBox(
                                width: 72,
                                height: 72,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Brand.gold,
                                    shape: const CircleBorder(),
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: p.toggle,
                                  child: busy && !(st?.playing == false)
                                      ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                                      : Icon(player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 38, color: Colors.white),
                                ),
                              );
                            },
                          ),
                          IconButton(
                            iconSize: 30,
                            color: Brand.brownDark,
                            tooltip: 'Forward 15 seconds',
                            onPressed: () => p.skip(const Duration(seconds: 15)),
                            icon: const Icon(Icons.forward_10_rounded),
                          ),
                          IconButton(
                            iconSize: 30,
                            color: Brand.brownDark,
                            onPressed: player.hasNext ? player.seekToNext : null,
                            icon: const Icon(Icons.skip_next_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          StreamBuilder<double>(
                            stream: player.speedStream,
                            builder: (context, snap) {
                              final speed = snap.data ?? 1.0;
                              return TextButton.icon(
                                onPressed: () {
                                  final i = _speeds.indexOf(speed);
                                  player.setSpeed(_speeds[(i + 1) % _speeds.length]);
                                },
                                icon: const Icon(Icons.speed_rounded, color: Brand.brown),
                                label: Text('${speed}x', style: const TextStyle(color: Brand.brown)),
                              );
                            },
                          ),
                          const SizedBox(width: 12),
                          DownloadButton(saveKey: a.saveKey, onStart: () => AppScope.of(context).downloads.download(a), size: 40),
                        ],
                      ),
                      if (a.description.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        const Divider(),
                        const SizedBox(height: 16),
                        SmartText(a.description, style: text.bodyMedium?.copyWith(height: 1.5)),
                      ],
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
