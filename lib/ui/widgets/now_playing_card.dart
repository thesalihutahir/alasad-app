import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config.dart';
import '../../data/models.dart';
import '../app_scope.dart';
import '../format.dart';
import '../site.dart';
import '../theme.dart';
import 'download_button.dart';
import 'smart_text.dart';

/// The website's audio player card: artwork, title, seek bar, controls,
/// "Download MP3", date and size. Plays only when the user taps play.
class NowPlayingCard extends StatelessWidget {
  const NowPlayingCard({super.key, required this.audio, required this.queue});
  final AudioItem audio;
  final List<AudioItem> queue;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final p = scope.player;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Brand.brownDark.withValues(alpha: 0.10), blurRadius: 30, offset: const Offset(0, 12))],
      ),
      child: ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final isCurrent = p.current?.id == audio.id && p.current?.source == audio.source;
          final player = p.player;
          return Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(width: 200, height: 200, child: Img(audio.coverUrl)),
              ),
              const SizedBox(height: 22),
              if (audio.category.isNotEmpty) Tag(audio.category),
              const SizedBox(height: 10),
              SmartText(audio.title, textAlign: TextAlign.center, maxLines: 4, style: agencyStyle(26, height: 1.1)),
              if (audio.speaker.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  audio.speaker,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Brand.gray, fontSize: 13.5),
                ),
              ],
              const SizedBox(height: 18),
              StreamBuilder<Duration>(
                stream: isCurrent ? player.positionStream : const Stream<Duration>.empty(),
                builder: (context, snap) {
                  final dur = isCurrent ? (player.duration ?? Duration.zero) : Duration.zero;
                  var pos = isCurrent ? (snap.data ?? player.position) : Duration.zero;
                  if (pos > dur) pos = dur;
                  return Column(
                    children: [
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          activeTrackColor: Brand.gold,
                          inactiveTrackColor: const Color(0xFFF0E9DF),
                          thumbColor: Brand.gold,
                          overlayShape: SliderComponentShape.noOverlay,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                        ),
                        child: Slider(value: dur.inMilliseconds == 0 ? 0 : pos.inMilliseconds / dur.inMilliseconds, onChanged: dur.inMilliseconds == 0 ? null : (v) => player.seek(dur * v)),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(formatDuration(pos), style: const TextStyle(fontSize: 11.5, color: Brand.lightGray)),
                          Text(dur == Duration.zero ? '--:--' : formatDuration(dur), style: const TextStyle(fontSize: 11.5, color: Brand.lightGray)),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: tr('Back 15 seconds'),
                    onPressed: isCurrent ? () => p.skip(const Duration(seconds: -15)) : null,
                    icon: const Icon(Icons.replay_10_rounded, size: 30, color: Brand.brown),
                  ),
                  const SizedBox(width: 18),
                  StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    builder: (context, snap) {
                      final st = snap.data;
                      final loading = isCurrent && (st?.processingState == ProcessingState.loading || st?.processingState == ProcessingState.buffering);
                      final playing = isCurrent && (st?.playing ?? false) && st?.processingState != ProcessingState.completed;
                      return SizedBox(
                        width: 72,
                        height: 72,
                        child: Material(
                          color: Brand.gold,
                          shape: const CircleBorder(),
                          elevation: 6,
                          shadowColor: Brand.gold.withValues(alpha: 0.5),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () async {
                              if (isCurrent) {
                                if (st?.processingState == ProcessingState.completed) await player.seek(Duration.zero);
                                await p.toggle();
                                return;
                              }
                              final q = queue.any((a) => a.id == audio.id) ? queue : [audio];
                              await p.playQueue(q, q.indexWhere((a) => a.id == audio.id));
                              if (context.mounted && p.error != null) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(p.error!)));
                              }
                            },
                            child: Center(
                              child: loading
                                  ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                                  : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 40),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 18),
                  IconButton(
                    tooltip: tr('Forward 30 seconds'),
                    onPressed: isCurrent ? () => p.skip(const Duration(seconds: 30)) : null,
                    icon: const Icon(Icons.forward_30_rounded, size: 30, color: Brand.brown),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (audio.audioUrl.isNotEmpty) DownloadButton(saveKey: audio.saveKey, onStart: () => scope.downloads.download(audio), label: 'DOWNLOAD MP3'),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (audio.date != null) ...[
                    const Icon(Icons.calendar_today_outlined, size: 13, color: Brand.lightGray),
                    const SizedBox(width: 5),
                    Text(longDate(audio.date), style: const TextStyle(fontSize: 12, color: Brand.lightGray)),
                  ],
                  if (audio.date != null && audio.fileSize.isNotEmpty) const SizedBox(width: 16),
                  if (audio.fileSize.isNotEmpty) ...[
                    const Icon(Icons.sd_storage_outlined, size: 13, color: Brand.lightGray),
                    const SizedBox(width: 5),
                    Text(audio.fileSize, style: const TextStyle(fontSize: 12, color: Brand.lightGray)),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Like (counted once per phone) and share buttons.
class LikeShareRow extends StatefulWidget {
  const LikeShareRow({super.key, required this.collection, required this.id, required this.likes, required this.title, required this.webPath, this.compact = false, this.likeable = true});

  /// False where the website has no likes (videos), so the button is hidden.
  final bool likeable;

  /// Inside an InfoStrip: no outer padding, smaller pills, share in dark brown.
  final bool compact;
  final String collection;
  final String id;
  final int likes;
  final String title;
  final String webPath;

  @override
  State<LikeShareRow> createState() => _LikeShareRowState();
}

class _LikeShareRowState extends State<LikeShareRow> {
  bool _liked = false;
  int _bonus = 0;

  String get _key => 'liked_${widget.collection}_${widget.id}';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _liked = p.getBool(_key) ?? false);
    });
  }

  Future<void> _like() async {
    if (_liked) return;
    setState(() {
      _liked = true;
      _bonus = 1;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
    if (!mounted) return;
    try {
      await AppScope.of(context).content.api.increment(widget.collection, widget.id, 'likes');
    } catch (_) {
      // Offline: the like is kept on the phone only.
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.likes + _bonus;
    void share() => SharePlus.instance.share(ShareParams(text: '${widget.title}\n${AppConfig.siteUrl}${widget.webPath}'));
    if (widget.compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.likeable) ...[
            _Pill(icon: _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, label: '$count', active: _liked, onTap: _like, small: true),
            const SizedBox(width: 8),
          ],
          _Pill(icon: Icons.share_outlined, label: 'Share', onTap: share, small: true, dark: true),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      child: Row(
        children: [
          if (widget.likeable) ...[
            _Pill(icon: _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, label: count > 0 ? '$count' : 'Like', active: _liked, onTap: _like),
            const SizedBox(width: 10),
          ],
          _Pill(
            icon: Icons.share_outlined,
            label: 'Share',
            onTap: () => SharePlus.instance.share(ShareParams(text: '${widget.title}\n${AppConfig.siteUrl}${widget.webPath}')),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.onTap, this.active = false, this.small = false, this.dark = false});
  final bool small;
  final bool dark;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : (active ? (small ? const Color(0xFFEF4444) : Brand.gold) : Brand.brown);
    return Material(
      color: dark ? Brand.brownDark : (active ? (small ? const Color(0xFFFEF2F2) : const Color(0xFFFDF0E3)) : Brand.sand),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: small ? 13 : 16, vertical: small ? 8 : 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: small ? 15 : 17, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: small ? 12 : 13, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The brown band at the top of a play page with a back pill and a label pill.
class PlayBand extends StatelessWidget {
  const PlayBand({super.key, required this.back, required this.label, required this.onBack});
  final String back;
  final String label;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    Widget pill(String text, {IconData? icon, VoidCallback? onTap, bool gold = false}) => Material(
      color: gold ? Brand.gold : Colors.white.withValues(alpha: 0.12),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 14, color: Colors.white), const SizedBox(width: 6)],
              Text(
                text.toUpperCase(),
                style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      height: 150,
      color: Brand.brownDark,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      alignment: Alignment.topCenter,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          pill(back, icon: Icons.arrow_back_rounded, onTap: onBack),
          pill(label, gold: true),
        ],
      ),
    );
  }
}
