import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import 'kit.dart';

/// The website admin's InfoSheet (components/admin/kit.js), for the app:
/// a dark header (cover, kicker, title, chips, close), white fact tiles in two
/// columns, optional extra blocks, and labelled actions on one row.
///
/// Used for everything the web admin shows in a modal: activity entries,
/// inbox items (messages, applications, inquiries), donations and partner logos.

enum InfoTone { sand, primary, danger }

class InfoFact {
  const InfoFact(this.label, this.value, {this.wide = false, this.copy = false});
  final String label;
  final String value;

  /// Takes the full width (long values such as emails, dates, devices).
  final bool wide;

  /// Tap copies the value.
  final bool copy;
}

class InfoAction {
  const InfoAction(this.icon, this.label, this.onTap, {this.tone = InfoTone.sand});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final InfoTone tone;
}

/// Opens [sheet] in the app's modal (swipe down, tap outside or X to close).
Future<T?> showInfoSheet<T>(BuildContext context, Widget Function(BuildContext) sheet) {
  HapticFeedback.selectionClick();
  return showAdminSheet<T>(context, sheet, handle: false);
}

class InfoSheet extends StatelessWidget {
  const InfoSheet({
    super.key,
    required this.kicker,
    required this.title,
    this.chips = const [],
    this.image = '',
    this.imageContain = false,
    this.leading,
    this.facts = const [],
    this.description = '',
    this.descriptionLabel = 'Description',
    this.children = const [],
    this.actions = const [],
  });

  final String kicker;
  final String title;
  final List<String> chips;
  final String image;

  /// Logos are shown whole on white instead of cropped.
  final bool imageContain;

  /// Shown in the header instead of the image (an avatar, for example).
  final Widget? leading;
  final List<InfoFact> facts;
  final String description;
  final String descriptionLabel;
  final List<Widget> children;
  final List<InfoAction> actions;

  static final _arabic = RegExp(r'[\u0600-\u06FF]');

  @override
  Widget build(BuildContext context) {
    final shown = facts.where((f) => f.value.trim().isNotEmpty).toList();
    final isAr = _arabic.hasMatch(title);
    final hasImage = image.startsWith('http');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ---- dark header ----
        Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(color: Brand.brownDark),
          child: Stack(
            children: [
              if (hasImage && !imageContain)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.25,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: CachedNetworkImage(imageUrl: image, fit: BoxFit.cover, errorWidget: (_, _, _) => const SizedBox()),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 10, 18),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (leading != null) ...[
                          Padding(padding: const EdgeInsets.only(top: 4), child: leading!),
                          const SizedBox(width: 14),
                        ] else if (hasImage) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              width: 78,
                              height: 78,
                              color: imageContain ? Colors.white : null,
                              padding: imageContain ? const EdgeInsets.all(8) : null,
                              child: CachedNetworkImage(
                                imageUrl: image,
                                fit: imageContain ? BoxFit.contain : BoxFit.cover,
                                errorWidget: (_, _, _) => const ColoredBox(color: Color(0x22FFFFFF)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  kicker.toUpperCase(),
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.8, color: Color(0xFFF0A64A)),
                                ),
                                const SizedBox(height: 3),
                                SizedBox(
                                  width: double.infinity,
                                  child: Text(
                                    title,
                                    textAlign: isAr ? TextAlign.right : TextAlign.left,
                                    textDirection: isAr ? TextDirection.rtl : null,
                                    style: TextStyle(fontFamily: isAr ? 'Tajawal' : 'Agency', fontWeight: isAr ? FontWeight.w700 : null, fontSize: isAr ? 18 : 22, height: 1.15, color: Colors.white),
                                  ),
                                ),
                                if (chips.any((c) => c.isNotEmpty)) ...[
                                  const SizedBox(height: 7),
                                  Wrap(
                                    spacing: 5,
                                    runSpacing: 5,
                                    children: [
                                      for (final c in chips.where((c) => c.isNotEmpty))
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                                          child: Text(
                                            c,
                                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(context),
                          style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.1)),
                          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // ---- facts, description, extra blocks ----
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(14, 14, 14, actions.isEmpty ? 14 + MediaQuery.of(context).padding.bottom : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (shown.isNotEmpty)
                  LayoutBuilder(
                    builder: (_, c) {
                      final half = (c.maxWidth - 8) / 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i < shown.length; i++)
                            FadeSlideIn(
                              index: i,
                              child: InfoFactTile(fact: shown[i], width: shown[i].wide || shown[i].value.length > 22 ? c.maxWidth : half),
                            ),
                        ],
                      );
                    },
                  ),
                if (description.trim().isNotEmpty) ...[
                  if (shown.isNotEmpty) const SizedBox(height: 8),
                  InfoBlock(
                    label: descriptionLabel,
                    child: SelectableText(
                      description.trim(),
                      textDirection: _arabic.hasMatch(description) ? TextDirection.rtl : null,
                      style: _arabic.hasMatch(description)
                          ? const TextStyle(fontFamily: 'Amiri', fontSize: 16, height: 1.8, color: Brand.gray)
                          : const TextStyle(fontSize: 13.5, height: 1.6, color: Brand.gray),
                    ),
                  ),
                ],
                for (final w in children) ...[const SizedBox(height: 8), w],
              ],
            ),
          ),
        ),

        // ---- every action on one row ----
        if (actions.isNotEmpty)
          Container(
            color: Colors.white,
            padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.of(context).padding.bottom),
            child: Row(
              children: [
                for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: _ActionTile(actions[i]))],
              ],
            ),
          ),
      ],
    );
  }
}

/// A white tile with a small uppercase label, for longer content in an [InfoSheet].
class InfoBlock extends StatelessWidget {
  const InfoBlock({super.key, required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1, color: Brand.lightGray),
        ),
        const SizedBox(height: 5),
        child,
      ],
    ),
  );
}

class InfoFactTile extends StatelessWidget {
  const InfoFactTile({super.key, required this.fact, required this.width});
  final InfoFact fact;
  final double width;
  @override
  Widget build(BuildContext context) {
    final tile = Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (fact.copy ? '${fact.label} · tap to copy' : fact.label).toUpperCase(),
            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: Brand.lightGray),
          ),
          const SizedBox(height: 2),
          Text(
            fact.value,
            maxLines: fact.wide ? 4 : 3,
            overflow: TextOverflow.ellipsis,
            textDirection: InfoSheet._arabic.hasMatch(fact.value) ? TextDirection.rtl : null,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.brownDark),
          ),
        ],
      ),
    );
    if (!fact.copy) return tile;
    return GestureDetector(
      onTap: () {
        Clipboard.setData(ClipboardData(text: fact.value));
        toast(context, '${fact.label} copied.');
      },
      child: tile,
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile(this.a);
  final InfoAction a;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (a.tone) {
      InfoTone.primary => (Brand.gold, Colors.white),
      InfoTone.danger => (const Color(0xFFFBE9E4), const Color(0xFFB54A2A)),
      InfoTone.sand => (Brand.sand, Brand.brownDark),
    };
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          HapticFeedback.selectionClick();
          a.onTap();
        },
        child: SizedBox(
          height: 58,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(a.icon, size: 19, color: fg),
              const SizedBox(height: 3),
              Text(
                a.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full date and time in Nigeria (WAT, UTC+1), like the website: "22 Dec 2026, 08:49:14".
String watDateTime(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final w = d.toUtc().add(const Duration(hours: 1));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${w.day} ${m[w.month - 1]} ${w.year}, ${two(w.hour)}:${two(w.minute)}:${two(w.second)}';
}
