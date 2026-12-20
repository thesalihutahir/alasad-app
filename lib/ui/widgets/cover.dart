import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Square artwork. Falls back to the foundation's mark when there is no
/// cover or when offline and the image was never cached.
class Cover extends StatelessWidget {
  const Cover({super.key, this.url, this.size = 52, this.radius = 10});

  final String? url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: Brand.sand,
      padding: EdgeInsets.all(size * 0.14),
      child: Image.asset('assets/images/mark.png', fit: BoxFit.contain),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: url == null
            ? fallback
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
