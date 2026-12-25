// The website's shared page kit (components/site/detail.js), for every "view" page:
// one dark header card per item, a white info strip with like and share,
// white panels, compact related rows, and light motion that respects
// the phone's "remove animations" setting.
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../../data/models.dart';
import '../site.dart';
import '../theme.dart';
import 'justified_text.dart';
import 'smart_text.dart';

bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Fades and lifts its child into place once, when first built (website: ui-rise / data-reveal).
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child, this.delay = Duration.zero, this.offset = 14});
  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: const Cubic(0.2, 0.7, 0.2, 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    if (reduceMotion(context)) {
      _c.value = 1;
    } else if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _t.value,
      child: Transform.translate(offset: Offset(0, widget.offset * (1 - _t.value)), child: child),
    ),
  );
}

/// Shrinks slightly while pressed (website: ui-press).
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, required this.onTap, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: widget.onTap,
    onLongPress: widget.onLongPress,
    onTapDown: widget.onTap == null ? null : (_) => _set(true),
    onTapUp: (_) => _set(false),
    onTapCancel: () => _set(false),
    child: AnimatedScale(
      scale: _down && !reduceMotion(context) ? 0.97 : 1,
      duration: const Duration(milliseconds: 120),
      child: widget.child,
    ),
  );
}

enum CoverShape { book, square, wide, none }

class _HeaderChip extends StatelessWidget {
  const _HeaderChip(this.text, {required this.first});
  final String text;
  final bool first;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: first ? Brand.gold : Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(30)),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(color: first ? Colors.white : Colors.white.withValues(alpha: 0.85), fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1),
    ),
  );
}

/// Dark header card for a single item: blurred cover behind, the cover itself,
/// chips (first one gold), title, subtitle, meta and actions.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.title,
    this.cover,
    this.shape = CoverShape.square,
    this.chips = const [],
    this.subtitle,
    this.meta,
    this.backLabel = 'Back',
    this.onBack,
    this.top,
    this.backdrop,
    this.child,
    this.titleAbove = false,
    this.onSubtitle,
  });

  /// Opens the playlist or show named in [subtitle].
  final VoidCallback? onSubtitle;

  /// The title sits on its own line just above [top] (video pages), at body
  /// size in Agency, instead of the big centred title under it.
  final bool titleAbove;

  final String title;
  final String? cover;
  final CoverShape shape;
  final List<String> chips;
  final String? subtitle;
  final String? meta;
  final String backLabel;
  final VoidCallback? onBack;

  /// Shown above the title instead of a cover (e.g. the video player).
  final Widget? top;
  final String? backdrop;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final img = cover == null && (shape == CoverShape.book || shape == CoverShape.square) ? 'assets/images/fallback.webp' : cover;
    final bg = backdrop ?? cover;
    final ar = isArabic(title);
    final chipList = chips.where((c) => c.trim().isNotEmpty).toList();
    Widget? coverBox;
    if (img != null && shape != CoverShape.none) {
      final (w, ratio, r) = switch (shape) {
        CoverShape.book => (128.0, 2 / 3, 12.0),
        CoverShape.square => (156.0, 1.0, 16.0),
        _ => (double.infinity, 16 / 9, 16.0),
      };
      coverBox = Container(
        width: w,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 28, offset: Offset(0, 14))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(r),
          child: AspectRatio(aspectRatio: ratio, child: Img(img)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
      child: Reveal(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Container(
            color: Brand.brownDark,
            child: Stack(
              children: [
                if (bg != null && bg.isNotEmpty)
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.28,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                        child: Transform.scale(scale: 1.15, child: Img(bg)),
                      ),
                    ),
                  ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x662B1D0D), Color(0xCC432E16), Brand.brownDark],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (onBack != null)
                        Row(
                          children: [
                          Pressable(
                            onTap: onBack,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(30)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.arrow_back_rounded, size: 14, color: Colors.white.withValues(alpha: 0.8)),
                                  const SizedBox(width: 6),
                                  Text(backLabel, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11, fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ),
                          if (titleAbove && chipList.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                spacing: 6,
                                runSpacing: 6,
                                children: [for (var i = 0; i < chipList.length; i++) _HeaderChip(chipList[i], first: i == 0)],
                              ),
                            ),
                          ],
                          ],
                        ),
                      if (titleAbove) ...[
                        const SizedBox(height: 14),
                        SmartText(
                          title,
                          textAlign: ar ? TextAlign.right : TextAlign.left,
                          style: ar ? const TextStyle(fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white, height: 1.35) : agencyStyle(16, color: Colors.white, height: 1.35),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          GestureDetector(
                            onTap: onSubtitle,
                            child: SmartText(subtitle!, textAlign: ar ? TextAlign.right : TextAlign.left, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12)),
                          ),
                        ],
                      ],
                      if (top != null) ...[SizedBox(height: titleAbove ? 10 : 14), top!],
                      if (!titleAbove) ...[
                      if (coverBox != null) ...[const SizedBox(height: 16), Center(child: coverBox)],
                      const SizedBox(height: 18),
                      if (chipList.isNotEmpty) ...[
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (var i = 0; i < chipList.length; i++)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: i == 0 ? Brand.gold : Colors.white.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                child: Text(
                                  chipList[i].toUpperCase(),
                                  style: TextStyle(color: i == 0 ? Colors.white : Colors.white.withValues(alpha: 0.85), fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                      SmartText(
                        title,
                        textAlign: TextAlign.center,
                        style: ar ? const TextStyle(fontFamily: 'Tajawal', fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white) : agencyStyle(28, color: Colors.white, height: 1.08),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        SmartText(subtitle!, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
                      ],
                      if (meta != null && meta!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(meta!, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11.5)),
                      ],
                      if (child != null) ...[const SizedBox(height: 18), child!],
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Two equal buttons side by side (Read online | Download).
class ActionPair extends StatelessWidget {
  const ActionPair(this.first, this.second, {super.key});
  final Widget first;
  final Widget? second;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: first),
      if (second != null) ...[const SizedBox(width: 10), Expanded(child: second!)],
    ],
  );
}

/// Gold pill button for the dark header.
class PrimaryAction extends StatelessWidget {
  const PrimaryAction({super.key, required this.label, required this.icon, this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => _ActionPill(label: label, icon: icon, onTap: onTap, fill: Brand.gold, fg: Colors.white);
}

/// Outlined pill button for the dark header.
class SecondaryAction extends StatelessWidget {
  const SecondaryAction({super.key, required this.label, required this.icon, this.onTap, this.active = false});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool active;
  @override
  Widget build(BuildContext context) => _ActionPill(
    label: label,
    icon: icon,
    onTap: onTap,
    fill: active ? Colors.white : Colors.white.withValues(alpha: 0.1),
    fg: active ? Brand.brownDark : Colors.white,
    border: active ? null : Colors.white.withValues(alpha: 0.2),
  );
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.label, required this.icon, required this.onTap, required this.fill, required this.fg, this.border});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color fill;
  final Color fg;
  final Color? border;
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.5 : 1,
    child: Pressable(
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(30), border: border == null ? null : Border.all(color: border!)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: fg),
            const SizedBox(width: 7),
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    ),
  );
}

typedef Fact = ({IconData icon, String label});

/// White strip under the header: small facts on the left, like and share on the right. Wraps instead of overflowing.
class InfoStrip extends StatelessWidget {
  const InfoStrip({super.key, this.facts = const [], this.trailing, this.bottom});
  final List<Fact> facts;
  final Widget? trailing;

  /// An extra row under the facts (e.g. Download on video pages).
  final Widget? bottom;
  @override
  Widget build(BuildContext context) {
    final f = facts.where((x) => x.label.trim().isNotEmpty).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Reveal(
        delay: const Duration(milliseconds: 80),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    for (final x in f)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(x.icon, size: 14, color: Brand.gold),
                          const SizedBox(width: 5),
                          Flexible(child: Text(x.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.gray))),
                        ],
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
          if (bottom != null) ...[const SizedBox(height: 10), bottom!],
            ],
          ),
        ),
      ),
    );
  }
}

/// White card with an optional heading.
class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.icon, this.action, required this.child, this.padding = const EdgeInsets.all(16)});
  final String? title;
  final IconData? icon;
  final Widget? action;
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final ar = title != null && isArabic(title!);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Reveal(
        delay: const Duration(milliseconds: 140),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Row(
                  textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 18, color: Brand.gold), const SizedBox(width: 8)],
                    Expanded(
                      child: Text(
                        title!,
                        textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                        style: ar ? const TextStyle(fontFamily: 'Tajawal', fontSize: 18, fontWeight: FontWeight.w800, color: Brand.brownDark) : agencyStyle(21),
                      ),
                    ),
                    ?action,
                  ],
                ),
                const SizedBox(height: 12),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Long description text.
class Prose extends StatelessWidget {
  const Prose(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final ar = isArabic(text);
    return JustifiedText(
      text,
      arabic: ar,
      style: ar ? const TextStyle(fontFamily: 'Amiri', fontSize: 18, height: 1.85, color: Color(0xFF4B5563)) : const TextStyle(fontSize: 15, height: 1.68, color: Color(0xFF4B5563)),
    );
  }
}

/// Compact row used for "more like this" lists inside a Panel.
class RelatedRow extends StatelessWidget {
  const RelatedRow({super.key, required this.title, required this.onTap, this.image, this.meta, this.shape = CoverShape.square, this.active = false, this.trailing});
  final String title;
  final String? image;
  final String? meta;
  final CoverShape shape;
  final bool active;
  final VoidCallback onTap;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final box = switch (shape) {
      CoverShape.book => const Size(48, 72),
      CoverShape.wide => const Size(96, 54),
      _ => const Size(56, 56),
    };
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: active ? Brand.sand : Colors.transparent, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: box.width, height: box.height, child: Img(image)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SmartText(title, maxLines: 2, style: TextStyle(fontSize: 13.5, height: 1.3, fontWeight: FontWeight.w700, color: active ? Brand.gold : Brand.brownDark)),
                  if (meta != null && meta!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(meta!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Brand.lightGray)),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Card on a horizontal shelf (series, playlists, collections): white frame, square cover, kind and title.
class ShelfCard extends StatelessWidget {
  const ShelfCard({super.key, required this.title, required this.onTap, this.image, this.kind, this.count, this.countIcon, this.width = 160, this.book = false});
  final String title;
  final String? image;
  final String? kind;
  final int? count;
  final IconData? countIcon;
  final double? width;
  final bool book;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final ar = isArabic(title);
    return Pressable(
      onTap: onTap,
      child: Container(
        width: width,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: book ? 2 / 3 : 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Img(image),
                    if (count != null)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(20)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (countIcon != null) ...[Icon(countIcon, size: 11, color: Colors.white), const SizedBox(width: 3)],
                              Text('$count', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (kind != null) Text(kind!.toUpperCase(), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1, color: Brand.gold)),
                  const SizedBox(height: 2),
                  SmartText(
                    title,
                    maxLines: 2,
                    style: ar ? const TextStyle(fontFamily: 'Tajawal', fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark) : agencyStyle(16.5, height: 1.1),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
