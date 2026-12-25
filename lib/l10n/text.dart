import 'package:material_ui/material_ui.dart' as m;
import 'package:material_ui/material_ui.dart' show BuildContext, Color, InlineSpan, Locale, StatelessWidget, StrutStyle, TextAlign, TextDirection, TextHeightBehavior, TextOverflow, TextScaler, TextStyle, TextWidthBasis, Widget;

import 'lang.dart';

/// Same as Flutter's Text, but shows menu words in the chosen language
/// (see lang.dart). Text that isn't in the word list shows as it is.
class Text extends StatelessWidget {
  const Text(
    String this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : textSpan = null;

  const Text.rich(
    InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : data = null;

  final String? data;
  final InlineSpan? textSpan;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    if (textSpan != null) {
      return m.Text.rich(textSpan!, style: style, strutStyle: strutStyle, textAlign: textAlign, textDirection: textDirection, locale: locale, softWrap: softWrap, overflow: overflow, textScaler: textScaler, maxLines: maxLines, semanticsLabel: semanticsLabel, textWidthBasis: textWidthBasis, textHeightBehavior: textHeightBehavior, selectionColor: selectionColor);
    }
    final shown = tr(data!);
    // Arabic menu words use Tajawal (the owner's rule for short Arabic lines).
    // Agency has no Arabic letters, so Arabic in an Agency heading uses Tajawal.
    final arabic = _arabic.hasMatch(shown);
    final st = arabic && ((shown != data && Lang.rtl) || style?.fontFamily == 'Agency') ? (style ?? const TextStyle()).copyWith(fontFamily: 'Tajawal') : style;
    return m.Text(shown, style: st, strutStyle: strutStyle, textAlign: textAlign, textDirection: textDirection, locale: locale, softWrap: softWrap, overflow: overflow, textScaler: textScaler, maxLines: maxLines, semanticsLabel: semanticsLabel, textWidthBasis: textWidthBasis, textHeightBehavior: textHeightBehavior, selectionColor: selectionColor);
  }
}

final _arabic = RegExp(r'[\u0600-\u06FF]');
