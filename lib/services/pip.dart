import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// Picture-in-Picture for uploaded videos (Android). The video page tells the
/// phone a video is playing; when the person leaves the app, Android moves it
/// to a small window and the app shows only the picture there.
class Pip {
  static const _ch = MethodChannel('alasad/pip');
  static final active = ValueNotifier<bool>(false);
  static VideoPlayerController? controller;
  static bool? _available;

  static void init() {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'changed') active.value = call.arguments == true;
    });
  }

  static Future<bool> available() async {
    try {
      return _available ??= await _ch.invokeMethod<bool>('available') ?? false;
    } catch (_) {
      return _available = false;
    }
  }

  /// [c] is playing: let Android take it to a small window when the app is left.
  static Future<void> arm(VideoPlayerController c, bool on) async {
    if (on) controller = c;
    final size = c.value.size;
    try {
      await _ch.invokeMethod('setAuto', {'on': on, 'w': size.width.round(), 'h': size.height.round()});
    } catch (_) {}
  }

  static Future<void> release(VideoPlayerController c) async {
    if (controller != c) return;
    controller = null;
    try {
      await _ch.invokeMethod('setAuto', {'on': false});
    } catch (_) {}
  }

  static Future<bool> enter(VideoPlayerController c) async {
    controller = c;
    await arm(c, c.value.isPlaying);
    try {
      return await _ch.invokeMethod<bool>('enter') ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// Wraps the whole app: in the small window only the video is shown; the
/// pages stay alive underneath so everything is as it was when it opens again.
class PipHost extends StatelessWidget {
  const PipHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: Pip.active,
    builder: (context, on, _) {
      final c = Pip.controller;
      final show = on && c != null && c.value.isInitialized;
      return Stack(
        fit: StackFit.expand,
        children: [
          Offstage(offstage: show, child: TickerMode(enabled: !show, child: child)),
          if (show)
            ColoredBox(
              color: Colors.black,
              child: Center(child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c))),
            ),
        ],
      );
    },
  );
}
