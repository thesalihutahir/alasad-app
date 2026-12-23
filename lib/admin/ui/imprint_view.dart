import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../video_upload.dart';

/// The foundation's imprint drawn over a video preview, exactly as it will be drawn into the
/// file: scale = min(W / artW, H / artH); the art's top half in the top-right corner, its bottom
/// half in the bottom-left corner (the same rule as the website).
class ImprintOverlay extends StatefulWidget {
  const ImprintOverlay({super.key, required this.videoWidth, required this.videoHeight, this.visible = true});

  final int videoWidth;
  final int videoHeight;
  final bool visible;

  @override
  State<ImprintOverlay> createState() => _ImprintOverlayState();
}

class _ImprintOverlayState extends State<ImprintOverlay> {
  static final Map<String, ui.Image> _cache = {};
  ui.Image? _art;
  String _asset = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ImprintOverlay old) {
    super.didUpdateWidget(old);
    _load();
  }

  Future<void> _load() async {
    final asset = imprintAsset(widget.videoWidth, widget.videoHeight);
    if (asset == _asset) return;
    _asset = asset;
    var img = _cache[asset];
    if (img == null) {
      final bytes = (await rootBundle.load(asset)).buffer.asUint8List();
      final codec = await ui.instantiateImageCodec(bytes);
      img = _cache[asset] = (await codec.getNextFrame()).image;
    }
    if (mounted && _asset == asset) setState(() => _art = img);
  }

  @override
  Widget build(BuildContext context) {
    final art = _art;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: widget.visible && art != null ? 1 : 0,
        duration: const Duration(milliseconds: 220),
        child: art == null ? const SizedBox.expand() : CustomPaint(size: Size.infinite, painter: ImprintPainter(art)),
      ),
    );
  }
}

class ImprintPainter extends CustomPainter {
  ImprintPainter(this.art);
  final ui.Image art;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    final aw = art.width.toDouble(), ah = art.height.toDouble();
    final scale = (w / aw) < (h / ah) ? w / aw : h / ah;
    final half = (ah / 2).floorToDouble();
    final p = Paint()..filterQuality = FilterQuality.medium;
    c.drawImageRect(art, Rect.fromLTWH(0, 0, aw, half), Rect.fromLTRB(w - aw * scale, 0, w, half * scale), p);
    c.drawImageRect(art, Rect.fromLTWH(0, half, aw, ah - half), Rect.fromLTRB(0, h - (ah - half) * scale, aw * scale, h), p);
  }

  @override
  bool shouldRepaint(ImprintPainter old) => old.art != art;
}
