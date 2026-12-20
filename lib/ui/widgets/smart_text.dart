import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';

/// Text that switches to right-to-left and an Arabic font when the content is Arabic.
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
      style: ar ? s.copyWith(fontFamily: 'Tajawal', height: 1.35) : s,
    );
  }
}
