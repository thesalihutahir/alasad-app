import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../../data/models.dart';

/// Text that switches to right-to-left and an Arabic font when the content is Arabic.
/// Owner rule: Tajawal for headings and short lines, Amiri for longer text.
class SmartText extends StatelessWidget {
  const SmartText(this.text, {super.key, this.style, this.maxLines, this.textAlign});

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final ar = isArabic(text);
    final s = (style ?? DefaultTextStyle.of(context).style);
    return Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      textAlign: textAlign,
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      style: !ar
          ? s
          : isLongArabic(text)
          ? s.copyWith(fontFamily: 'Amiri', fontSize: (s.fontSize ?? 14) + 2, height: 1.8, fontWeight: FontWeight.w400)
          : s.copyWith(fontFamily: 'Tajawal', height: 1.35),
    );
  }
}

/// Arabic text long enough to read as running text (a sentence or more).
bool isLongArabic(String text) => text.contains('\n') || text.trim().length > 70;
