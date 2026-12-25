import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';

import '../theme.dart';
import 'lion_paths.dart';

final List<Path> _paths = [for (final d in lionPaths) parseSvgPathData(d)];
final Rect _bounds = _paths.map((p) => p.getBounds()).reduce((a, b) => a.expandToInclude(b));

/// The website's lion head, drawn stroke by stroke in gold and then filled.
/// [draw] and [fill] go from 0 to 1.
class LionPainter extends CustomPainter {
  LionPainter({required this.draw, required this.fill, this.fillColor = Brand.sand, this.strokeColor = Brand.gold, this.optical = true});

  final double draw;
  final double fill;
  final Color fillColor;
  final Color strokeColor;

  /// The mane makes the head look off-centre in its box, so a centred lion is moved
  /// left by 0.089 of its height (the same amount as the website and Admin app).
  final bool optical;

  @override
  void paint(Canvas canvas, Size size) {
    final b = _bounds.inflate(60);
    final scale = (size.width / b.width) < (size.height / b.height) ? size.width / b.width : size.height / b.height;
    canvas.save();
    final shift = optical ? -0.089 * _bounds.height * scale : 0.0;
    canvas.translate((size.width - b.width * scale) / 2 + shift, (size.height - b.height * scale) / 2);
    canvas.scale(scale);
    canvas.translate(-b.left, -b.top);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 34
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = strokeColor;
    final fillPaint = Paint()..color = fillColor.withValues(alpha: fill.clamp(0.0, 1.0));
    final n = _paths.length;
    for (var i = 0; i < n; i++) {
      // Stagger each part, like the website.
      final start = i / (n + 2);
      final t = ((draw - start) / (1 - start) * 1.6).clamp(0.0, 1.0);
      if (fill > 0) canvas.drawPath(_paths[i], fillPaint);
      if (t <= 0) continue;
      for (final m in _paths[i].computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * t), stroke);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LionPainter old) => old.draw != draw || old.fill != fill;
}

/// Full-screen animated splash shown while the app starts.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(center: Alignment(0, -0.1), radius: 1.2, colors: [Color(0xFF5A3F20), Brand.brownDark, Color(0xFF2B1D0D)], stops: [0, 0.45, 1]),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.08,
            child: ColorFiltered(
              colorFilter: const ColorFilter.matrix([0.33, 0.33, 0.33, 0, 0, 0.33, 0.33, 0.33, 0, 0, 0.33, 0.33, 0.33, 0, 0, 0, 0, 0, 1, 0]),
              child: Image.asset('assets/images/heroes/home-main-hero.webp', fit: BoxFit.cover),
            ),
          ),
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final v = _c.value;
              final draw = Curves.easeInOut.transform((v / 0.62).clamp(0.0, 1.0));
              final fill = Curves.easeOut.transform(((v - 0.45) / 0.35).clamp(0.0, 1.0));
              final scale = 1 + 0.04 * Curves.easeInOut.transform(((v - 0.6) / 0.4).clamp(0.0, 1.0));
              return Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: const Offset(0, -10),
                    child: Transform.scale(
                      scale: scale,
                      child: CustomPaint(
                        size: const Size(190, 200),
                        painter: LionPainter(draw: draw, fill: fill, strokeColor: Brand.sand),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
