import 'package:material_ui/material_ui.dart';

import '../site.dart';
import '../theme.dart';
import 'kit.dart';
import 'smart_text.dart';

/// The website's list row for audios, episodes and videos:
/// thumbnail, category tag, size and date, title, and an action on the right.
class MediaRow extends StatelessWidget {
  const MediaRow({super.key, required this.title, required this.onTap, this.image, this.tag, this.size, this.date, this.subtitle, this.trailing, this.wideThumb = false, this.highlight = false});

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

  @override
  Widget build(BuildContext context) {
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
                      if (tag != null && tag!.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Brand.gold.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            tag!.toUpperCase(),
                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.9, color: Brand.gold),
                          ),
                        ),
                        const SizedBox(height: 5),
                      ],
                      SmartText(
                        title,
                        maxLines: 2,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: highlight ? Brand.gold : Brand.brownDark, height: 1.28),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[const SizedBox(height: 2), Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: meta)],
                      if (facts.isNotEmpty) ...[const SizedBox(height: 2), Text(facts, maxLines: 1, overflow: TextOverflow.ellipsis, style: meta)],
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
