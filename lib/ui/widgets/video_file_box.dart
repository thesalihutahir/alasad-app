import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../app_scope.dart';
import '../theme.dart';
import '../site.dart';

/// Plays a video uploaded through the website admin. Uses the saved copy when
/// the video is on the phone, otherwise streams it from the website's
/// permanent address (which hands out a fresh short-lived link each time).
class VideoFileBox extends StatefulWidget {
  const VideoFileBox({super.key, required this.url, this.localPath, this.poster, this.aspectRatio = 16 / 9});
  final String url;
  final String? localPath;
  final String? poster;
  final double aspectRatio;

  @override
  State<VideoFileBox> createState() => _VideoFileBoxState();
}

class _VideoFileBoxState extends State<VideoFileBox> {
  VideoPlayerController? _c;
  bool _loading = false;
  String? _error;

  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    // Only one thing plays at a time: stop the audio player first.
    final audio = AppScope.of(context).player.player;
    if (audio.playing) await audio.pause();
    final path = widget.localPath;
    final c = path != null && File(path).existsSync() ? VideoPlayerController.file(File(path)) : VideoPlayerController.networkUrl(Uri.parse(widget.url));
    try {
      await c.initialize();
      await c.play();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _c = c;
        _loading = false;
      });
    } catch (_) {
      await c.dispose();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not play this video. Check your internet and try again.';
      });
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return AspectRatio(
      aspectRatio: c != null ? c.value.aspectRatio.clamp(0.5, 2.4) : widget.aspectRatio.clamp(0.5, 2.4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: Colors.black,
          child: c != null
              ? VideoSurface(controller: c, onFullscreen: () => openFullscreenVideo(context, c))
              : GestureDetector(
                  onTap: _loading ? null : _start,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (widget.poster != null) Img(widget.poster),
                      Container(color: Colors.black.withValues(alpha: 0.3)),
                      Center(
                        child: _loading
                            ? const SizedBox(width: 34, height: 34, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))
                            : Container(
                                width: 64,
                                height: 64,
                                decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle),
                                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 38),
                              ),
                      ),
                      if (_error != null)
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 12,
                          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// The picture plus tap-to-show controls (play/pause, back 10 s, forward 10 s,
/// seek bar, times, full screen).
class VideoSurface extends StatefulWidget {
  const VideoSurface({super.key, required this.controller, this.onFullscreen, this.fullscreen = false});
  final VideoPlayerController controller;
  final VoidCallback? onFullscreen;
  final bool fullscreen;

  @override
  State<VideoSurface> createState() => _VideoSurfaceState();
}

class _VideoSurfaceState extends State<VideoSurface> {
  bool _show = true;
  Timer? _hide;

  VideoPlayerController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_tick);
    _autoHide();
  }

  @override
  void dispose() {
    c.removeListener(_tick);
    _hide?.cancel();
    super.dispose();
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  void _autoHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && c.value.isPlaying) setState(() => _show = false);
    });
  }

  void _toggleShow() {
    setState(() => _show = !_show);
    if (_show) _autoHide();
  }

  void _seekBy(int seconds) {
    final d = c.value.duration;
    var to = c.value.position + Duration(seconds: seconds);
    if (to < Duration.zero) to = Duration.zero;
    if (to > d) to = d;
    c.seekTo(to);
    _autoHide();
  }

  static String _t(Duration d) {
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    final v = c.value;
    final ended = v.duration > Duration.zero && v.position >= v.duration;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleShow,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(child: AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(c))),
          if (v.isBuffering && v.isPlaying) const Center(child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)),
          AnimatedOpacity(
            opacity: _show || !v.isPlaying ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: !(_show || !v.isPlaying),
              child: Container(
                color: Colors.black.withValues(alpha: 0.35),
                child: Stack(
                  children: [
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Round(icon: Icons.replay_10_rounded, onTap: () => _seekBy(-10)),
                          const SizedBox(width: 22),
                          _Round(
                            icon: ended ? Icons.replay_rounded : (v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                            big: true,
                            onTap: () {
                              if (ended) {
                                c.seekTo(Duration.zero);
                                c.play();
                              } else {
                                v.isPlaying ? c.pause() : c.play();
                              }
                              _autoHide();
                            },
                          ),
                          const SizedBox(width: 22),
                          _Round(icon: Icons.forward_10_rounded, onTap: () => _seekBy(10)),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 4,
                      bottom: widget.fullscreen ? 14 : 4,
                      child: Row(
                        children: [
                          Text(_t(v.position), style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 18,
                              child: VideoProgressIndicator(
                                c,
                                allowScrubbing: true,
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                colors: VideoProgressColors(playedColor: Brand.gold, bufferedColor: Colors.white.withValues(alpha: 0.45), backgroundColor: Colors.white.withValues(alpha: 0.2)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(_t(v.duration), style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                          IconButton(
                            onPressed: widget.onFullscreen,
                            icon: Icon(widget.fullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.onTap, this.big = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool big;
  @override
  Widget build(BuildContext context) => Material(
    color: big ? Brand.gold : Colors.black.withValues(alpha: 0.35),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox(width: big ? 60 : 44, height: big ? 60 : 44, child: Icon(icon, color: Colors.white, size: big ? 34 : 24)),
    ),
  );
}

/// Full-screen playback with the same controller, turned to landscape for
/// wide videos. The phone goes back to portrait when it closes.
Future<void> openFullscreenVideo(BuildContext context, VideoPlayerController c) async {
  final wide = c.value.aspectRatio >= 1;
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  if (wide) await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  if (!context.mounted) return;
  await Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: true,
      pageBuilder: (context, _, _) => Scaffold(
        backgroundColor: Colors.black,
        body: Builder(builder: (context) => VideoSurface(controller: c, fullscreen: true, onFullscreen: () => Navigator.of(context).pop())),
      ),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ),
  );
  await SystemChrome.setPreferredOrientations(const []);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
}
