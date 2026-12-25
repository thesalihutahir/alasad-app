import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../app_scope.dart';
import '../site.dart';
import '../theme.dart';
import 'kit.dart';
import 'smart_text.dart';

/// The website's list row for audios, episodes and videos:
/// thumbnail, category tag, size and date, title, and an action on the right.
class MediaRow extends StatelessWidget {
  const MediaRow({super.key, required this.title, required this.onTap, this.image, this.tag, this.size, this.date, this.subtitle, this.trailing, this.wideThumb = false, this.highlight = false, this.playingId});

  final String title;
  final VoidCallback onTap;
  final String? image;
  final String? tag;
  final String? size;
  final String? date;
  final String? subtitle;
  final Widget? trailing;
  final bool wideThumb;
  final bool highlight;

  /// The audio id this row stands for; the row shows "Now playing" while it plays.
  final String? playingId;

  @override
  Widget build(BuildContext context) {
    if (playingId == null) return _build(context, highlight, false);
    final player = AppScope.of(context).player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final cur = player.current?.id == playingId;
        return _build(context, highlight || cur, cur);
      },
    );
  }

  Widget _build(BuildContext context, bool highlight, bool playing) {
    const meta = TextStyle(fontSize: 11, color: Brand.lightGray);
    final facts = [if (size != null && size!.isNotEmpty) size!, if (date != null && date!.isNotEmpty) date!].join('  ·  ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: Reveal(
        offset: 10,
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: highlight ? const Color(0xFFFFF8EF) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: highlight ? Border.all(color: Brand.gold.withValues(alpha: 0.4)) : null,
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(width: wideThumb ? 104 : 64, height: wideThumb ? 58.5 : 64, child: Img(image)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (playing) ...[
                        const NowPlayingTag(),
                        const SizedBox(height: 5),
                      ] else if (tag != null && tag!.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: Brand.gold.withValues(alpha: 0.4))),
                          child: Text(tag!.toUpperCase(), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.9, color: Brand.gold)),
                        ),
                        const SizedBox(height: 5),
                      ],
                      SmartText(
                        title,
                        maxLines: 2,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: highlight ? Brand.gold : Brand.brownDark, height: 1.28),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: meta),
                      ],
                      if (facts.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(facts, maxLines: 1, overflow: TextOverflow.ellipsis, style: meta),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small gold "Now playing" label with moving bars (still while paused).
class NowPlayingTag extends StatelessWidget {
  const NowPlayingTag({super.key, this.dark = false});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final on = player.player.playing;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(6)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              EqualizerBars(playing: on && !reduceMotion(context)),
              const SizedBox(width: 5),
              Text(on ? 'NOW PLAYING' : 'PAUSED', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.9, color: Colors.white)),
            ],
          ),
        );
      },
    );
  }
}

class EqualizerBars extends StatefulWidget {
  const EqualizerBars({super.key, required this.playing, this.color = Colors.white, this.height = 9});
  final bool playing;
  final Color color;
  final double height;
  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(EqualizerBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) _c.repeat();
    if (!widget.playing && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => SizedBox(
      height: widget.height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 1.5),
            Container(
              width: 2,
              height: widget.height * (widget.playing ? 0.35 + 0.65 * (0.5 + 0.5 * math.sin((_c.value * 2 + i * 0.33) * math.pi * 2)).abs() : 0.5 + i * 0.15),
              decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(1)),
            ),
          ],
        ],
      ),
    ),
  );
}

class ShowingCount extends StatelessWidget {
  const ShowingCount(this.shown, this.total, this.noun, {super.key});
  final int shown;
  final int total;
  final String noun;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Center(child: MicroLabel('Showing $shown of $total $noun')),
  );
}
