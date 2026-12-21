import 'package:material_ui/material_ui.dart';

import '../site.dart';
import '../theme.dart';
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
    const meta = TextStyle(fontSize: 10.5, color: Brand.lightGray);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: highlight ? Brand.gold.withValues(alpha: 0.4) : const Color(0xFFF3F4F6)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(width: wideThumb ? 112 : 64, height: 64, child: Img(image)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (tag != null && tag!.isNotEmpty) Tag(tag!),
                          if (size != null && size!.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.description_outlined, size: 11, color: Brand.lightGray),
                                const SizedBox(width: 3),
                                Text(size!, style: meta),
                              ],
                            ),
                          if (date != null && date!.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.calendar_today_outlined, size: 10, color: Brand.lightGray),
                                const SizedBox(width: 3),
                                Text(date!, style: meta),
                              ],
                            ),
                        ],
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: Brand.lightGray),
                        ),
                      ],
                      const SizedBox(height: 5),
                      SmartText(
                        title,
                        maxLines: 2,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: highlight ? Brand.gold : Brand.brownDark, height: 1.25),
                      ),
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
