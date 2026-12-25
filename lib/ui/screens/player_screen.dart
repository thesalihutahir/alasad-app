import 'dart:math' as math;
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';
import 'package:share_plus/share_plus.dart';

import '../../config.dart';
import '../../data/models.dart';
import '../../services/downloads.dart';
import '../../services/player.dart';
import '../app_scope.dart';
import '../format.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/comments.dart';
import '../widgets/smart_text.dart';
import '../widgets/waveform.dart';
import 'audio_play_screen.dart';

/// Opens the player for whatever is playing now (from the mini player).
class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).player;
    final a = p.current;
    if (a == null) return const Scaffold(backgroundColor: Brand.brownDark, body: SizedBox.shrink());
    return AudioPlayScreen(id: a.id, item: a, queue: p.queue.length > 1 ? p.queue : null);
  }
}

/// Full-screen player: artwork, waveform, controls and the series list.
/// Shows [audio] until the user plays it; afterwards it follows the player
/// through [queue].
class PlayerView extends StatefulWidget {
  const PlayerView({super.key, required this.audio, required this.queue, this.description = '', this.commentsPath, this.queueTitle});
  final AudioItem audio;
  final List<AudioItem> queue;
  final String description;
  final String? commentsPath;
  final String? queueTitle;

  @override
  State<PlayerView> createState() => _PlayerViewState();
}

class _PlayerViewState extends State<PlayerView> {
  static const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  List<AudioItem> get _queue => widget.queue.any((a) => a.id == widget.audio.id) ? widget.queue : [widget.audio];

  Future<void> _play(int index) async {
    final p = AppScope.of(context).player;
    await p.playQueue(_queue, index);
    if (mounted && p.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(p.error!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final p = scope.player;
    final pad = MediaQuery.paddingOf(context);
    // Player controls and the waveform read left to right in every menu language.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
      backgroundColor: const Color(0xFF2B1D0D),
      body: ListenableBuilder(
        listenable: Listenable.merge([p, scope.downloads]),
        builder: (context, _) {
          final active = p.isQueue(_queue) && p.current != null;
          final a = active ? p.current! : widget.audio;
          final index = _queue.indexWhere((x) => x.id == a.id);
          final player = p.player;
          return DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5A3F20), Brand.brownDark, Color(0xFF2B1D0D)], stops: [0, 0.35, 0.75]),
            ),
            child: ListView(
              padding: EdgeInsets.fromLTRB(0, pad.top + 8, 0, pad.bottom + 32),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Row(
                    children: [
                      _GlassButton(icon: Icons.keyboard_arrow_down_rounded, tooltip: 'Close', onTap: () => Navigator.of(context).maybePop()),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              active ? 'NOW PLAYING' : 'READY TO PLAY',
                              style: const TextStyle(color: Brand.gold, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [if (a.series.isNotEmpty) a.series, if (_queue.length > 1 && index >= 0) trOf(index + 1, _queue.length)].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      _GlassButton(
                        icon: Icons.ios_share_rounded,
                        tooltip: 'Share',
                        onTap: () => SharePlus.instance.share(ShareParams(text: '${a.title}\n${AppConfig.siteUrl}/media/${a.source == 'podcasts' ? 'podcasts' : 'audios'}/play/${a.id}')),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(40, 24, 40, 0),
                  child: AspectRatio(
                    aspectRatio: 1.05,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 60, offset: Offset(0, 30))],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(30),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Img(a.coverUrl),
                            if (a.category.isNotEmpty)
                              Positioned(
                                left: 14,
                                bottom: 14,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(color: const Color(0x992B1D0D), borderRadius: BorderRadius.circular(20)),
                                  child: Text(
                                    a.category.toUpperCase(),
                                    style: const TextStyle(color: Brand.gold, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1.4),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 22, 32, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SmartText(a.title, maxLines: 3, style: agencyStyle(28, color: Brand.sand, height: 1.05)),
                      const SizedBox(height: 6),
                      Text([if (a.speaker.isNotEmpty) a.speaker, if (a.date != null) shortDate(a.date)].join(' · '), style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
                  child: StreamBuilder<Duration>(
                    stream: active ? player.positionStream : const Stream<Duration>.empty(),
                    builder: (context, snap) {
                      final dur = active ? (player.duration ?? Duration.zero) : Duration.zero;
                      var pos = active ? (snap.data ?? player.position) : Duration.zero;
                      if (pos > dur) pos = dur;
                      final prog = dur.inMilliseconds == 0 ? 0.0 : pos.inMilliseconds / dur.inMilliseconds;
                      const mono = TextStyle(color: Color(0x99F8F6F2), fontSize: 11.5, fontFeatures: [FontFeature.tabularFigures()]);
                      return Column(
                        children: [
                          Waveform(seed: a.id, progress: prog, playing: active && player.playing, onSeek: active && dur > Duration.zero ? (v) => player.seek(dur * v) : null),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(formatDuration(pos), style: mono),
                              Text(dur == Duration.zero ? '--:--' : formatDuration(dur), style: mono),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 10, 32, 0),
                  child: StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    builder: (context, snap) {
                      final st = snap.data;
                      final loading = active && (st?.processingState == ProcessingState.loading || st?.processingState == ProcessingState.buffering);
                      final playing = active && (st?.playing ?? false) && st?.processingState != ProcessingState.completed;
                      const c = Colors.white;
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            tooltip: 'Previous',
                            onPressed: active ? p.previous : (index > 0 ? () => _play(index - 1) : null),
                            icon: const Icon(Icons.skip_previous_rounded, size: 32, color: c),
                            disabledColor: Colors.white24,
                          ),
                          IconButton(
                            tooltip: 'Back 15 seconds',
                            onPressed: active ? () => p.skip(const Duration(seconds: -15)) : null,
                            icon: const Icon(Icons.replay_rounded, size: 28, color: c),
                          ),
                          Material(
                            color: Brand.gold,
                            shape: const CircleBorder(),
                            elevation: 10,
                            shadowColor: Brand.gold.withValues(alpha: 0.6),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () async {
                                if (!active) return _play(index < 0 ? 0 : index);
                                if (st?.processingState == ProcessingState.completed) await player.seek(Duration.zero);
                                await p.toggle();
                              },
                              child: SizedBox(
                                width: 76,
                                height: 76,
                                child: Center(
                                  child: loading
                                      ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                                      : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 42),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Forward 15 seconds',
                            onPressed: active ? () => p.skip(const Duration(seconds: 15)) : null,
                            icon: Transform.flip(flipX: true, child: const Icon(Icons.replay_rounded, size: 28, color: c)),
                          ),
                          IconButton(
                            tooltip: 'Next',
                            onPressed: active ? (player.hasNext ? p.next : null) : (index >= 0 && index < _queue.length - 1 ? () => _play(index + 1) : null),
                            icon: const Icon(Icons.skip_next_rounded, size: 32, color: c),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 18, 32, 0),
                  child: Row(
                    children: [
                      StreamBuilder<double>(
                        stream: player.speedStream,
                        builder: (context, snap) {
                          final speed = snap.data ?? 1.0;
                          return _Chip(label: '${speed}x', onTap: () => player.setSpeed(_speeds[(_speeds.indexOf(speed) + 1) % _speeds.length]));
                        },
                      ),
                      const SizedBox(width: 8),
                      ListenableBuilder(
                        listenable: p,
                        builder: (context, _) => _Chip(
                          icon: Icons.bedtime_outlined,
                          gold: p.sleepMode != 0,
                          label: switch (p.sleepMode) {
                            0 => 'Sleep',
                            -1 => 'End of lecture',
                            _ => trMin(math.max(1, (p.sleepAt!.difference(DateTime.now()).inSeconds / 60).ceil())),
                          },
                          onTap: () => _chooseSleep(context, p),
                        ),
                      ),
                      const Spacer(),
                      _DownloadChip(audio: a),
                    ],
                  ),
                ),
                if (_queue.length > 1) _UpNext(title: widget.queueTitle ?? (a.series.isNotEmpty ? a.series : 'Playlist'), queue: _queue, currentId: a.id, active: active, onTap: _play),
                if (widget.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: _DarkCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ABOUT',
                            style: TextStyle(color: Brand.gold, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2),
                          ),
                          const SizedBox(height: 8),
                          SmartText(widget.description, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14.5, height: 1.65)),
                        ],
                      ),
                    ),
                  ),
                if (widget.commentsPath != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: ColoredBox(
                        color: Brand.sand,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: CommentsSection(parentPath: widget.commentsPath!),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white.withValues(alpha: 0.12),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, color: Colors.white, size: 22)),
      ),
    ),
  );
}

const _sleeps = [(0, 'Off'), (15, '15 minutes'), (30, '30 minutes'), (45, '45 minutes'), (60, '1 hour'), (-1, 'When this lecture ends')];

/// Night listening: stop playing after a while (with a soft fade) or at the end of the lecture.
Future<void> _chooseSleep(BuildContext context, Player p) async {
  final mode = await showModalBottomSheet<int>(
    context: context,
    backgroundColor: Brand.brownDark,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Align(alignment: Alignment.centerLeft, child: Text('Sleep timer', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700))),
          ),
          for (final (m, label) in _sleeps)
            ListTile(
              title: Text(label, style: const TextStyle(color: Colors.white, fontSize: 14)),
              trailing: p.sleepMode == m ? const Icon(Icons.check_rounded, color: Brand.gold) : null,
              onTap: () => Navigator.pop(c, m),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (mode != null) p.setSleep(mode);
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.icon, this.onTap, this.gold = false});
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool gold;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.08),
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 16, color: gold ? Brand.gold : Colors.white), const SizedBox(width: 6)],
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DownloadChip extends StatelessWidget {
  const _DownloadChip({required this.audio});
  final AudioItem audio;
  @override
  Widget build(BuildContext context) {
    final d = AppScope.of(context).downloads;
    if (audio.audioUrl.isEmpty) return const SizedBox.shrink();
    return switch (d.stateOf(audio.saveKey)) {
      DownloadState.done => const _Chip(label: 'Saved offline', icon: Icons.check_rounded, gold: true),
      DownloadState.queued ||
      DownloadState.running => _Chip(label: 'Downloading ${(d.progressOf(audio.saveKey) * 100).round()}%', icon: Icons.downloading_rounded, onTap: () => d.cancel(audio.saveKey)),
      DownloadState.failed => _Chip(label: 'Retry download', icon: Icons.refresh_rounded, onTap: () => d.download(audio)),
      DownloadState.none => _Chip(label: 'Download${audio.fileSize.isEmpty ? '' : ' · ${audio.fileSize}'}', icon: Icons.download_rounded, onTap: () => d.download(audio)),
    };
  }
}

class _DarkCard extends StatelessWidget {
  const _DarkCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.06),
      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      borderRadius: BorderRadius.circular(26),
    ),
    child: child,
  );
}

class _UpNext extends StatelessWidget {
  const _UpNext({required this.title, required this.queue, required this.currentId, required this.active, required this.onTap});
  final String title;
  final List<AudioItem> queue;
  final String currentId;
  final bool active;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final d = AppScope.of(context).downloads;
    final cur = queue.indexWhere((a) => a.id == currentId);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
      child: _DarkCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'UP NEXT',
                        style: TextStyle(color: Brand.gold, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2),
                      ),
                      const SizedBox(height: 2),
                      SmartText(title, maxLines: 1, style: agencyStyle(22, color: Brand.sand)),
                    ],
                  ),
                ),
                Text(trN(queue.length, 'parts'), style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12)),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < queue.length; i++)
              Builder(
                builder: (context) {
                  final a = queue[i];
                  final isCur = i == cur;
                  final played = active && i < cur;
                  final saved = d.stateOf(a.saveKey) == DownloadState.done;
                  return Material(
                    color: isCur ? Brand.gold.withValues(alpha: 0.16) : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => onTap(i),
                      child: Opacity(
                        opacity: played ? 0.55 : 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 30,
                                child: isCur
                                    ? const Icon(Icons.graphic_eq_rounded, color: Brand.gold, size: 20)
                                    : Text(
                                        (i + 1).toString().padLeft(2, '0'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()]),
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SmartText(
                                      a.title,
                                      maxLines: 1,
                                      style: TextStyle(color: isCur ? Brand.gold : Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [if (isCur && active) 'Playing' else if (played) 'Played', if (saved) 'Saved' else if (a.fileSize.isNotEmpty) a.fileSize].join(' · '),
                                      style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11.5),
                                    ),
                                  ],
                                ),
                              ),
                              if (saved || played) const Icon(Icons.check_rounded, color: Brand.gold, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
