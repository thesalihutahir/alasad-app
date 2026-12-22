import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../ui/theme.dart';
import '../live.dart';

/// "Watch the test": during a private test Facebook hides the live from everyone, the Page included.
/// This asks the website every 5 seconds whether Facebook is receiving the picture, and plays
/// Facebook's admin-only preview (DASH) on this phone. The preview address is never shown.
class LiveTestPreview extends StatefulWidget {
  const LiveTestPreview({super.key, required this.service, this.play = true});
  final LiveService service;

  /// False on the phone that is streaming: it only shows whether Facebook receives the picture,
  /// so it does not spend its upload on downloading the same picture back.
  final bool play;

  @override
  State<LiveTestPreview> createState() => _LiveTestPreviewState();
}

class _LiveTestPreviewState extends State<LiveTestPreview> {
  Timer? _poll;
  Map<String, dynamic>? _p;
  bool _gone = false;
  VideoPlayerController? _c;
  String _playing = '';
  bool _watch = false;
  String? _playError;

  @override
  void initState() {
    super.initState();
    _check();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _c?.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final p = await widget.service.preview();
      if (!mounted) return;
      setState(() {
        _p = p;
        _gone = p == null;
      });
      if (_watch) await _ensurePlayer();
    } catch (_) {
      // Keep the last answer; the next check tries again.
    }
  }

  bool get _receiving => _p?['receiving'] == true;

  Future<void> _ensurePlayer() async {
    final url = '${_p?['previewUrl'] ?? ''}';
    if (!_receiving || url.isEmpty) return;
    final c = _c;
    if (c != null && _playing == url && !c.value.hasError) return;
    _playing = url;
    final next = VideoPlayerController.networkUrl(Uri.parse(url), formatHint: VideoFormat.dash, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    try {
      await next.initialize();
      await next.play();
      if (!mounted) {
        await next.dispose();
        return;
      }
      final old = _c;
      setState(() {
        _c = next;
        _playError = null;
      });
      await old?.dispose();
    } catch (_) {
      await next.dispose();
      _playing = '';
      if (mounted) setState(() => _playError = 'The preview could not be played yet. It tries again by itself.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    final p = _p;
    final receiving = _receiving;
    final kbps = (p?['kbps'] as num?)?.toInt() ?? 0;
    final size = (p?['width'] != null && p?['height'] != null) ? '${p!['width']}×${p['height']}' : '';
    final c = _c;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9C987)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lock_outline_rounded, size: 18, color: Color(0xFFC8891C)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Private test',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Brand.brownDark),
                ),
              ),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(shape: BoxShape.circle, color: receiving ? const Color(0xFF2FA866) : const Color(0xFFB9A88F)),
              ),
              const SizedBox(width: 6),
              Text(
                p == null ? 'Checking…' : (receiving ? 'Facebook is receiving the picture' : 'Not receiving yet'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              'Nobody else can see it, the Page included.',
              if (receiving && (size.isNotEmpty || kbps > 0)) [size, if (kbps > 0) '$kbps kbps'].where((x) => x.isNotEmpty).join(' · '),
            ].join(' '),
            style: const TextStyle(fontSize: 12.5, color: Brand.muted, height: 1.35),
          ),
          if (widget.play) ...[
            const SizedBox(height: 10),
            if (_watch && c != null && c.value.isInitialized)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio == 0 ? 16 / 9 : c.value.aspectRatio,
                  child: ColoredBox(color: Colors.black, child: VideoPlayer(c)),
                ),
              )
            else if (_watch)
              Container(
                height: 120,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  _playError ?? (receiving ? 'Loading the picture from Facebook…' : 'Waiting for the picture to reach Facebook…'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  setState(() => _watch = !_watch);
                  if (_watch) {
                    await _ensurePlayer();
                  } else {
                    final old = _c;
                    setState(() => _c = null);
                    _playing = '';
                    await old?.dispose();
                  }
                },
                icon: Icon(_watch ? Icons.stop_circle_outlined : Icons.play_circle_outline_rounded, size: 18),
                label: Text(_watch ? 'Stop watching' : 'Watch the test'),
              ),
            ),
            if (_watch) const Text('Facebook shows the picture a little late (about 10 to 30 seconds).', style: TextStyle(fontSize: 11.5, color: Brand.muted)),
          ],
        ],
      ),
    );
  }
}
