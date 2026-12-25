// Justified paragraphs. Arabic lines are stretched with kashidas (tatweel, U+0640)
// inside words before the spaces are widened, as in printed Arabic. English and
// Hausa are justified by spacing only (Flutter can't hyphenate).
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../../data/models.dart';

const _tatweel = '\u0640';

/// Letters that never join to the following letter, so no kashida can follow them.
const _nonJoiners = 'اأإآٱدذرزوؤةىءژ';

bool _isArabicLetter(int c) => (c >= 0x0620 && c <= 0x064A) || (c >= 0x066E && c <= 0x06D3);
bool _isMark(int c) => (c >= 0x064B && c <= 0x065F) || c == 0x0670 || (c >= 0x06D6 && c <= 0x06ED);

/// Places in [word] (string indices) where a kashida may go, best first (nearer the word's end).
List<int> _slots(String word) {
  if (word.contains('لله')) return const [];
  if (word.runes.where((c) => _isArabicLetter(c)).length < 3) return const []; // too short to stretch // keep the ligature of the Name of Allah intact
  final out = <int>[];
  final u = word.codeUnits;
  for (var i = 0; i < u.length; i++) {
    final c = u[i];
    if (!_isArabicLetter(c) || _nonJoiners.contains(word[i])) continue;
    var j = i + 1;
    while (j < u.length && _isMark(u[j])) {
      j++;
    }
    if (j >= u.length || !_isArabicLetter(u[j])) continue;
    // Not between lam and alef (they form a ligature).
    if (word[i] == 'ل' && 'اأإآ'.contains(word[j])) continue;
    out.add(j);
  }
  return out.reversed.toList();
}

/// Adds kashidas to an Arabic paragraph so each full line comes close to [width].
String kashidaJustify(String text, TextStyle style, double width, TextScaler scaler) {
  double measure(String s) {
    final p = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.rtl, textScaler: scaler)..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  final tw = measure(_tatweel);
  if (tw <= 0 || width <= 0) return text;
  final paragraphs = text.split('\n');
  final result = <String>[];
  for (final para in paragraphs) {
    final words = para.split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) {
      result.add(para);
      continue;
    }
    // Greedy line breaking, the same way the text engine does it.
    final lines = <List<String>>[];
    var cur = <String>[];
    for (final w in words) {
      final trial = [...cur, w].join(' ');
      if (cur.isNotEmpty && measure(trial) > width) {
        lines.add(cur);
        cur = [w];
      } else {
        cur.add(w);
      }
    }
    if (cur.isNotEmpty) lines.add(cur);

    final out = <String>[];
    for (var li = 0; li < lines.length; li++) {
      final line = [...lines[li]];
      if (li == lines.length - 1 || line.length < 2) {
        out.add(line.join(' '));
        continue;
      }
      final deficit = width - measure(line.join(' '));
      // Fill about 70% of the gap with kashidas (same rule as the website), leaving
      // the rest to spacing so the line never grows past the width and re-wraps.
      var n = ((deficit * 0.7) / tw).floor();
      final slots = [for (final w in line) _slots(w)];
      final perWord = List.filled(line.length, 0);
      // Longest words are stretched first.
      final order = List.generate(line.length, (i) => i)..sort((a, b) => line[b].length.compareTo(line[a].length));
      var round = 0;
      while (n > 0 && round < 3) {
        var placed = false;
        for (final i in order) {
          if (n <= 0) break;
          if (slots[i].isEmpty || perWord[i] > round) continue;
          perWord[i]++;
          n--;
          placed = true;
        }
        if (!placed) break;
        round++;
      }
      for (var i = 0; i < line.length; i++) {
        if (perWord[i] == 0) continue;
        final at = slots[i].first;
        line[i] = line[i].substring(0, at) + _tatweel * perWord[i] + line[i].substring(at);
      }
      out.add(line.join(' '));
    }
    result.add(out.join(' '));
  }
  return result.join('\n');
}

/// A justified paragraph: kashidas for Arabic, spacing for other languages.
class JustifiedText extends StatelessWidget {
  const JustifiedText(this.text, {super.key, required this.style, this.arabic});
  final String text;
  final TextStyle style;

  /// Defaults to detecting Arabic in [text].
  final bool? arabic;

  @override
  Widget build(BuildContext context) {
    final ar = arabic ?? isArabic(text);
    if (!ar) return Text(text, style: style, textAlign: TextAlign.justify);
    final scaler = MediaQuery.textScalerOf(context);
    final s = DefaultTextStyle.of(context).style.merge(style);
    return LayoutBuilder(
      builder: (context, box) => Text(
        kashidaJustify(text, s, box.maxWidth, scaler),
        style: style,
        textAlign: TextAlign.justify,
        textDirection: TextDirection.rtl,
      ),
    );
  }
}
