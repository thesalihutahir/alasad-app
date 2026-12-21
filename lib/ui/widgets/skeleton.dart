import 'package:material_ui/material_ui.dart';

/// Shimmering placeholder used while content loads.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) {
          final x = -1.5 + 3 * _c.value;
          return LinearGradient(
            begin: Alignment(x - 1, 0),
            end: Alignment(x + 1, 0),
            colors: const [Color(0xFFECE5DA), Color(0xFFF7F2EB), Color(0xFFECE5DA)],
            stops: const [0.3, 0.5, 0.7],
          ).createShader(r);
        },
        child: child,
      ),
    );
  }
}

class Bone extends StatelessWidget {
  const Bone({super.key, this.width, this.height = 14, this.radius = 10, this.margin});
  final double? width;
  final double height;
  final double radius;
  final EdgeInsets? margin;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    margin: margin,
    decoration: BoxDecoration(color: const Color(0xFFECE5DA), borderRadius: BorderRadius.circular(radius)),
  );
}

/// List rows (thumbnail + two lines), for audio, podcast, video and search lists.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 6, this.wide = false});
  final int count;
  final bool wide;
  @override
  Widget build(BuildContext context) => Shimmer(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Bone(width: wide ? 104 : 60, height: 60, radius: 14),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Bone(width: 70, height: 10),
                        const SizedBox(height: 8),
                        Bone(width: i.isEven ? 200 : 150, height: 14),
                        const SizedBox(height: 6),
                        const Bone(width: 110, height: 10),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// Two-column card grid (eBooks, albums).
class SkeletonGrid extends StatelessWidget {
  const SkeletonGrid({super.key, this.count = 4, this.ratio = 2 / 3});
  final int count;
  final double ratio;
  @override
  Widget build(BuildContext context) => Shimmer(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 16) / 2;
          return Wrap(
            spacing: 16,
            runSpacing: 20,
            children: [
              for (var i = 0; i < count; i++)
                SizedBox(
                  width: w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Bone(width: w, height: w / ratio, radius: 14),
                      const SizedBox(height: 10),
                      Bone(width: w * 0.8, height: 12),
                      const SizedBox(height: 6),
                      Bone(width: w * 0.5, height: 10),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

/// A full page placeholder: hero block then a list.
class SkeletonPage extends StatelessWidget {
  const SkeletonPage({super.key, this.hero = 200});
  final double hero;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Shimmer(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Bone(height: hero, radius: 26),
        ),
      ),
      const SkeletonList(count: 5),
    ],
  );
}
