import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../../ui/widgets/skeleton.dart';
import '../data.dart';
import '../api.dart';
import '../uploads.dart';
import '../errors.dart';

/// Room left at the bottom of tab pages for the floating nav bar.
const double adminNavInset = 110;

const _green = Color(0xFF2F7A45);
const _greenBg = Color(0xFFE8F3EA);
const _amber = Color(0xFFB86600);
const _amberBg = Color(0xFFFDF0DE);
const _red = Color(0xFFB54A2A);
const _redBg = Color(0xFFFBE9E4);
const _greyBg = Color(0xFFF3EDE4);

void push(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), margin: const EdgeInsets.fromLTRB(16, 0, 16, 96)));
}

Future<bool> confirm(BuildContext context, {required String title, String message = '', String action = 'Confirm', bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: Brand.sand,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        title,
        style: const TextStyle(fontFamily: 'Agency', fontSize: 24, color: Brand.brownDark),
      ),
      content: message.isEmpty ? null : Text(message, style: const TextStyle(color: Brand.brown, height: 1.45)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel', style: TextStyle(color: Brand.muted)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: danger ? _red : Brand.gold, shape: const StadiumBorder()),
          onPressed: () => Navigator.pop(c, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Page frame used by every admin screen: sand background, big Agency title
/// or a back button with a small title, and a scrolling body.
class AdminPage extends StatelessWidget {
  const AdminPage({
    super.key,
    this.title = '',
    this.bigTitle = '',
    this.actions = const [],
    required this.children,
    this.onRefresh,
    this.bottom,
    this.fab,
    this.padBottom = adminNavInset,
    this.leading,
  });

  final String title;
  final String bigTitle;
  final List<Widget> actions;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final Widget? bottom;
  final Widget? fab;
  final double padBottom;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: EdgeInsets.fromLTRB(20, 8, 20, padBottom + MediaQuery.paddingOf(context).bottom),
      children: [
        Row(
          children: [
            if (leading != null)
              leading!
            else ...[
              if (canPop && bigTitle.isEmpty) RoundButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => Navigator.maybePop(context)),
              if (bigTitle.isNotEmpty)
                Expanded(
                  child: Text(
                    bigTitle,
                    style: const TextStyle(fontFamily: 'Agency', fontSize: 36, height: 1, color: Brand.brownDark),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Brand.brownDark),
                  ),
                ),
              if (actions.isEmpty && bigTitle.isEmpty && canPop) const SizedBox(width: 44),
            ],
            for (final a in actions) Padding(padding: const EdgeInsets.only(left: 10), child: a),
          ],
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    );
    return Scaffold(
      backgroundColor: Brand.sand,
      floatingActionButton: fab == null ? null : Padding(padding: const EdgeInsets.only(bottom: 84), child: fab),
      bottomNavigationBar: bottom,
      body: SafeArea(
        bottom: false,
        child: onRefresh == null ? list : RefreshIndicator(color: Brand.gold, onRefresh: onRefresh!, child: list),
      ),
    );
  }
}

class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.onTap, this.tooltip = '', this.color = Brand.brownDark, this.badge = 0});
  final IconData icon;

  /// Unread count shown as a gold dot with the number (0 hides it).
  final int badge;
  final VoidCallback onTap;
  final String tooltip;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Brand.brownDark.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 2))],
            ),
            child: badge <= 0
                ? Icon(icon, size: 21, color: color)
                : Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(icon, size: 21, color: color),
                      Positioned(
                        top: 6,
                        right: 4,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 17),
                          height: 17,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Brand.gold,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Text(
                            badge > 9 ? '9+' : '$badge',
                            style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, height: 1),
                          ),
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

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.trailing, this.gold = false});
  final String text;
  final Widget? trailing;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10, left: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(fontSize: 10.5, letterSpacing: 2, fontWeight: FontWeight.w700, color: gold ? Brand.gold : const Color(0xFF9A8D7C)),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Text(
      text,
      style: const TextStyle(fontSize: 12.5, color: Color(0xFF9A8D7C), fontWeight: FontWeight.w700),
    ),
  );
}

/// A list of rows. Grouped (one white card with hairlines) for menus and settings;
/// [spaced] (one white card per row, like the website's new list cards) for content.
/// Rows fade and slide in once, a few at a time.
class CardList extends StatelessWidget {
  const CardList({super.key, required this.children, this.spaced = false});
  final List<Widget> children;
  final bool spaced;

  @override
  Widget build(BuildContext context) {
    if (spaced) {
      return Column(
        children: [
          for (var i = 0; i < children.length; i++)
            FadeSlideIn(
              index: i,
              child: Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                child: Container(
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  clipBehavior: Clip.antiAlias,
                  child: children[i],
                ),
              ),
            ),
        ],
      );
    }
    return FadeSlideIn(
      child: Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const Divider(height: 1, thickness: 1, color: Color(0xFFF1EBE2), indent: 14, endIndent: 14), children[i]],
          ],
        ),
      ),
    );
  }
}

/// Light entrance: fades in and rises 10 px. Later items wait a little (capped), so long lists stay quick.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final delay = (index.clamp(0, 8)) * 0.07;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + index.clamp(0, 8) * 40),
      curve: Interval(delay / (1 + delay), 1, curve: Curves.easeOutCubic),
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 10), child: c),
      ),
      child: child,
    );
  }
}

/// Small outlined label, like the website's type tags (AUDIO, VIDEO...).
class TagPill extends StatelessWidget {
  const TagPill(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      border: Border.all(color: Brand.gold.withValues(alpha: 0.45)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: Brand.gold),
    ),
  );
}

/// Opens a bottom-sheet modal in the app's style (sand, rounded top, drag handle).
Future<T?> showAdminSheet<T>(BuildContext context, Widget Function(BuildContext) builder, {bool handle = true}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Brand.sand,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  clipBehavior: Clip.antiAlias,
  sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 220)),
  builder: (c) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (handle)
        Container(
          margin: const EdgeInsets.only(top: 10, bottom: 4),
          width: 40,
          height: 4,
          decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(2)),
        ),
      Flexible(child: builder(c)),
    ],
  ),
);

class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, {super.key, this.size = 40, this.dark = false});
  final IconData icon;
  final double size;
  final bool dark;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: dark ? Brand.gold.withValues(alpha: 0.2) : const Color(0xFFFBF3E7), borderRadius: BorderRadius.circular(size * 0.35)),
    child: Icon(icon, color: Brand.gold, size: size * 0.5),
  );
}

class Row2 extends StatelessWidget {
  const Row2({
    super.key,
    this.leading,
    required this.title,
    this.subtitle = '',
    this.trailing,
    this.onTap,
    this.locked = false,
    this.bold = true,
    this.dense = false,
    this.tag = '',
    this.meta = '',
    this.onLongPress,
  });
  final Widget? leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool locked;
  final bool bold;
  final bool dense;

  /// Website-style eyebrow above the title: an outlined [tag] and a grey [meta] (date...).
  final String tag;
  final String meta;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onLongPress: onLongPress,
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: dense ? 10 : 12),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tag.isNotEmpty || meta.isNotEmpty) ...[
                    Row(
                      children: [
                        if (tag.isNotEmpty) ...[TagPill(tag), const SizedBox(width: 6)],
                        if (meta.isNotEmpty)
                          Flexible(
                            child: Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10.5, color: Brand.lightGray),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                  ],
                  Text(
                    title,
                    maxLines: tag.isNotEmpty || meta.isNotEmpty ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w400, fontSize: 14.5, color: Brand.brownDark),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Brand.muted),
                    ),
                  ],
                ],
              ),
            ),
            if (locked)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.lock_outline_rounded, size: 16, color: Color(0xFFB8A990)),
              ),
            if (trailing != null) Padding(padding: const EdgeInsets.only(left: 8), child: trailing),
            if (onTap != null && trailing == null)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(Icons.chevron_right_rounded, color: Color(0xFFC9BBA6)),
              ),
          ],
        ),
      ),
    );
  }
}

class ThumbImage extends StatelessWidget {
  const ThumbImage(this.url, {super.key, this.size = 50, this.icon = Icons.image_outlined});
  final String? url;
  final double size;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final u = url ?? '';
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: SizedBox(
        width: size,
        height: size,
        child: u.startsWith('http')
            ? CachedNetworkImage(
                imageUrl: u,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => _ph(),
                placeholder: (_, _) => const ColoredBox(color: Color(0xFFEFE6D8)),
              )
            : _ph(),
      ),
    );
  }

  Widget _ph() => Container(
    color: const Color(0xFFFBF3E7),
    child: Icon(icon, color: Brand.gold, size: size * 0.45),
  );
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 42, this.dark = false, this.photoUrl});
  final String name;
  final double size;
  final bool dark;

  /// The person's profile photo. The initial shows while it loads and when there is none.
  final String? photoUrl;
  @override
  Widget build(BuildContext context) {
    final initial = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: dark ? Brand.brownDark : Brand.beige, shape: BoxShape.circle),
      child: Text(
        name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: size * 0.38, color: dark ? Brand.beige : Brand.brownDark),
      ),
    );
    final url = (photoUrl ?? '').trim();
    if (!url.startsWith('http')) return initial;
    return ClipOval(
      child: CachedNetworkImage(imageUrl: url, width: size, height: size, fit: BoxFit.cover, memCacheWidth: (size * 3).round(), placeholder: (_, _) => initial, errorWidget: (_, _, _) => initial),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key, this.publishAt});
  final String status;
  final DateTime? publishAt;

  @override
  Widget build(BuildContext context) {
    final s = status.toLowerCase();
    var (fg, bg) = (Brand.muted, _greyBg);
    if (['published', 'active', 'approved', 'success', 'replied', 'partnered', 'upcoming', 'visible', 'public', 'subscribed'].contains(s)) (fg, bg) = (_green, _greenBg);
    if (['scheduled', 'pending', 'new', 'contacted', 'paused', 'postponed', 'invited'].contains(s)) (fg, bg) = (_amber, _amberBg);
    if (['rejected', 'declined', 'voided', 'failed', 'suspended', 'revoked', 'closed'].contains(s)) (fg, bg) = (_red, _redBg);
    var label = status;
    if (s == 'scheduled' && publishAt != null) {
      final d = publishAt!.toLocal();
      label = '${d.day}/${d.month} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg, letterSpacing: 0.3),
      ),
    );
  }
}

class GoldButton extends StatelessWidget {
  const GoldButton(this.label, {super.key, required this.onTap, this.icon, this.busy = false, this.dark = false, this.outline = false, this.danger = false});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final bool dark;
  final bool outline;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final bg = outline ? Colors.white : (danger ? _red : (dark ? Brand.brownDark : Brand.gold));
    final fg = outline ? (danger ? _red : Brand.brownDark) : Colors.white;
    return SizedBox(
      height: 54,
      child: Material(
        color: onTap == null && !busy ? bg.withValues(alpha: 0.5) : bg,
        shape: StadiumBorder(side: outline ? const BorderSide(color: Brand.line, width: 1.5) : BorderSide.none),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: busy ? null : onTap,
          child: Center(
            child: busy
                ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[Icon(icon, size: 19, color: fg), const SizedBox(width: 8)],
                      Text(
                        label,
                        style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15.5),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class FabPill extends StatelessWidget {
  const FabPill({super.key, required this.label, required this.onTap, this.icon = Icons.add_rounded});
  final String label;
  final VoidCallback onTap;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Material(
    color: Brand.gold,
    shape: const StadiumBorder(),
    elevation: 6,
    shadowColor: Brand.gold.withValues(alpha: 0.5),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 21),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ],
        ),
      ),
    ),
  );
}

class ChipBar extends StatelessWidget {
  const ChipBar({super.key, required this.labels, required this.selected, required this.onSelect});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final on = i == selected;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onSelect(i);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 15),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? Brand.brownDark : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? Brand.brownDark : const Color(0xFFEFE8DE)),
              ),
              child: Text(
                labels[i],
                style: TextStyle(fontSize: 13, color: on ? Colors.white : Brand.gray, fontWeight: on ? FontWeight.w700 : FontWeight.w400),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Underlined sub-tabs ("Tracks · 128   Series · 14").
class SubTabs extends StatelessWidget {
  const SubTabs({super.key, required this.labels, required this.selected, required this.onSelect, this.trailing});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          GestureDetector(
            onTap: () => onSelect(i),
            child: Container(
              margin: const EdgeInsets.only(right: 18),
              padding: const EdgeInsets.only(bottom: 5),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: i == selected ? Brand.gold : Colors.transparent, width: 2)),
              ),
              child: Text(
                labels[i],
                style: TextStyle(fontSize: 13, fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400, color: i == selected ? Brand.brownDark : Brand.muted),
              ),
            ),
          ),
        const Spacer(),
        ?trailing,
      ],
    );
  }
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel(this.message, {super.key, this.onRetry});
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
    child: Column(
      children: [
        const Icon(Icons.cloud_off_rounded, color: Brand.gold, size: 30),
        const SizedBox(height: 10),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.brown, height: 1.4),
        ),
        if (onRetry != null) ...[
          const SizedBox(height: 12),
          TextButton(
            onPressed: onRetry,
            child: const Text(
              'Try again',
              style: TextStyle(color: Brand.gold, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ],
    ),
  );
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel(this.message, {super.key, this.icon = Icons.inbox_outlined});
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
    child: Column(
      children: [
        Icon(icon, color: const Color(0xFFC9BBA6), size: 34),
        const SizedBox(height: 10),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.muted),
        ),
      ],
    ),
  );
}

/// Shimmering placeholder rows inside a white card while a list loads.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.rows = 6});
  final int rows;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Shimmer(
      child: Column(
        children: [
          for (var i = 0; i < rows; i++)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Bone(width: 50, height: 50, radius: 14),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Bone(height: 13), SizedBox(height: 8), Bone(width: 120, height: 10)]),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// Asks for the password again before a sensitive action (the website does the same).
Future<bool> askPassword(BuildContext context, AdminData data) async {
  final ctrl = TextEditingController();
  var busy = false;
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        backgroundColor: Brand.sand,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'Confirm your password',
          style: TextStyle(fontFamily: 'Agency', fontSize: 24, color: Brand.brownDark),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('For your security, this action needs your password.', style: TextStyle(color: Brand.brown)),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                hintText: 'Password',
                errorText: error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Brand.line),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(c, false),
            child: const Text('Cancel', style: TextStyle(color: Brand.muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder()),
            onPressed: busy
                ? null
                : () async {
                    setState(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      await data.auth.reauthenticate(ctrl.text);
                      if (c.mounted) Navigator.pop(c, true);
                    } catch (e) {
                      setState(() {
                        busy = false;
                        error = plainError(e);
                      });
                    }
                  },
            child: const Text('Confirm'),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}

String ago(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays == 1) return 'Yesterday';
  if (diff.inDays < 7) return '${diff.inDays} days ago';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]}${d.year == DateTime.now().year ? '' : ' ${d.year}'}';
}

/// Opens a page over the whole app, hiding the nav bar (editors, details).
Future<T?> pushFull<T>(BuildContext context, Widget page) => Navigator.of(context, rootNavigator: true).push<T>(MaterialPageRoute(builder: (_) => page));

/// The website's dashed "choose a file" area: an icon, a line and a short note.
class DropArea extends StatelessWidget {
  const DropArea({super.key, required this.icon, required this.title, this.note, this.onTap});
  final IconData icon;
  final String title;
  final String? note;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: CustomPaint(
      painter: _DashPainter(),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        decoration: BoxDecoration(color: const Color(0xFFFCFAF6), borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            IconBubble(icon, size: 44),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark),
            ),
            if (note != null) ...[
              const SizedBox(height: 3),
              Text(
                note!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: Brand.muted, height: 1.35),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE5D6BF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A white section card with an icon and a heading (Video, Details, Organise...), as on the website.
class FormSection extends StatelessWidget {
  const FormSection({super.key, required this.title, required this.children, this.icon, this.note});
  final String title;
  final IconData? icon;
  final String? note;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[IconBubble(icon!, size: 36), const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontFamily: 'Agency', fontSize: 21, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.1),
                  ),
                  if (note != null) Text(note!, style: const TextStyle(fontSize: 12, color: Brand.muted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...children,
      ],
    ),
  );
}

/// A picture that fills its box: an uploaded link, or a file on this phone.
class CoverImage extends StatelessWidget {
  const CoverImage(this.url, {super.key});
  final String url;
  @override
  Widget build(BuildContext context) {
    if (url.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => const ColoredBox(color: Color(0xFFEFE6D8)),
      );
    }
    if (url.startsWith('/')) return Image.file(File(url), fit: BoxFit.cover);
    return const ColoredBox(color: Color(0xFFEFE6D8));
  }
}

/// Two-step sign-in for Super Admins: the website emails a 6-digit code; once it is typed
/// here this phone is trusted for 90 days. Returns true when the phone is confirmed.
Future<bool> askSecondStep(BuildContext context, AdminData data) async {
  final ctrl = TextEditingController();
  var busy = false;
  var sent = false;
  var shown = data.auth.email;
  String? error;
  Future<void> send(void Function(void Function()) setState) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await data.api.post('/api/admin/second-step/start', const {});
      if ('${r['email'] ?? ''}'.isNotEmpty) shown = '${r['email']}';
      sent = true;
    } catch (e) {
      // Asked again within 45 seconds: the last code still works.
      if (e is AdminApiException && e.code == 'too_soon') {
        sent = true;
        error = 'A code was sent less than a minute ago. Use that one, or wait a moment.';
      } else {
        error = plainError(e);
      }
    }
    setState(() => busy = false);
  }

  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) {
        if (!sent && !busy && error == null) Future.microtask(() => send(setState));
        return AlertDialog(
          backgroundColor: Brand.sand,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text(
            'Confirm this phone',
            style: TextStyle(fontFamily: 'Agency', fontSize: 24, color: Brand.brownDark),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(sent ? 'We emailed a 6-digit code to $shown. Type it here. It works for 10 minutes.' : 'Sending a code to $shown…', style: const TextStyle(color: Brand.brown)),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autofocus: true,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  hintText: '6-digit code',
                  counterText: '',
                  errorText: error,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Brand.line),
                  ),
                ),
              ),
              TextButton(onPressed: busy ? null : () => send(setState), child: const Text('Send a new code')),
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(c, false),
              child: const Text('Cancel', style: TextStyle(color: Brand.muted)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder()),
              onPressed: busy
                  ? null
                  : () async {
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        final r = await data.api.post('/api/admin/second-step/verify', {'code': ctrl.text.trim(), 'deviceName': 'Al-Asad Admin app (Android)'});
                        final t = '${r['deviceToken'] ?? ''}';
                        if (t.isEmpty) throw AdminApiException('That code did not work. Try again.');
                        await data.auth.setDeviceToken(t);
                        if (c.mounted) Navigator.pop(c, true);
                      } catch (e) {
                        setState(() {
                          busy = false;
                          error = plainError(e);
                        });
                      }
                    },
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    ),
  );
  ctrl.dispose();
  return ok ?? false;
}

/// A picked photo, from memory in the browser version or from the phone's file.
Widget pickedImage(PickedFile f, {BoxFit fit = BoxFit.cover}) => f.inMemory ? Image.memory(f.bytes!, fit: fit) : Image.file(f.file, fit: fit);
