import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Same bar heights as the website's WaveformAudioPlayer (barsFor), so an
/// audio looks the same on the site and in the app.
List<double> barsFor(String seed, int count) {
  int imul(int a, int b) => (a * b) & 0xFFFFFFFF;
  var h = 2166136261;
  for (final c in seed.codeUnits) {
    h = (h ^ c) & 0xFFFFFFFF;
    h = imul(h, 16777619);
  }
  double rand() {
    h = (h ^ ((h << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    h = (h ^ (h >> 17)) & 0xFFFFFFFF;
    h = (h ^ ((h << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return (h % 1000) / 1000;
  }

  final out = <double>[];
  var prev = 0.5;
  for (var i = 0; i < count; i++) {
    final v = 0.25 + 0.75 * (0.55 * rand() + 0.45 * prev);
    out.add(v.clamp(0.18, 1.0));
    prev = v;
  }
  return out;
}

/// Scrubbable waveform: tap or drag to seek. Bars near the play head pulse
/// while playing, like the website.
class Waveform extends StatefulWidget {
  const Waveform({super.key, required this.seed, required this.progress, this.onSeek, this.playing = false, this.height = 64, this.dark = true});
  final String seed;
  final double progress;
  final ValueChanged<double>? onSeek;
  final bool playing;
  final double height;
  final bool dark;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  double? _drag;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(Waveform old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_pulse.isAnimating) _pulse.repeat(reverse: true);
    if (!widget.playing && _pulse.isAnimating) _pulse.stop();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final count = (box.maxWidth / 7).floor().clamp(20, 90);
        final bars = barsFor(widget.seed, count);
        double at(Offset p) => (p.dx / box.maxWidth).clamp(0.0, 1.0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: widget.onSeek == null ? null : (d) => widget.onSeek!(at(d.localPosition)),
          onHorizontalDragUpdate: widget.onSeek == null ? null : (d) => setState(() => _drag = at(d.localPosition)),
          onHorizontalDragEnd: widget.onSeek == null
              ? null
              : (_) {
                  if (_drag != null) widget.onSeek!(_drag!);
                  setState(() => _drag = null);
                },
          child: SizedBox(
            height: widget.height,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) => CustomPaint(size: Size(box.maxWidth, widget.height), painter: _WavePainter(bars, _drag ?? widget.progress, widget.playing ? _pulse.value : 0, widget.dark)),
            ),
          ),
        );
      },
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.bars, this.progress, this.pulse, this.dark);
  final List<double> bars;
  final double progress;
  final double pulse;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final n = bars.length;
    const gap = 3.0;
    final w = (size.width - gap * (n - 1)) / n;
    final head = (progress * n).floor();
    final played = Paint()..color = Brand.gold;
    final rest = Paint()..color = dark ? const Color(0x47F8F6F2) : const Color(0xFFD1D5DB);
    for (var i = 0; i < n; i++) {
      var h = bars[i] * size.height;
      if ((i - head).abs() <= 2 && pulse > 0) h *= 1 - 0.4 * pulse * (1 - (i - head).abs() / 3);
      final x = i * (w + gap);
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, (size.height - h) / 2, w, h), Radius.circular(w / 2));
      canvas.drawRRect(r, i < head ? played : rest);
    }
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.progress != progress || o.pulse != pulse || o.bars != bars;
}
