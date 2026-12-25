import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../services/pip.dart';
import '../app_scope.dart';
import '../site.dart';
import '../theme.dart';
import 'lion.dart';
import 'waveform.dart';

/// What plays after this video ("Up next").
class VideoNext {
  const VideoNext({required this.title, required this.onPlay, this.image});
  final String title;
  final String? image;
  final VoidCallback onPlay;
}

const _deck = Color(0xFF2B1D0D);
const _deckTop = Color(0xFF3A2813);
const _soft = Color(0xFFF6C27A);
const _speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
const _sleeps = [(0, 'Off'), (15, '15 min'), (30, '30 min'), (60, '1 hour'), (-1, 'At the end')];
const _nextSeconds = 8;
const _rateKey = 'video_rate';

String fmtTime(double s) {
  if (!s.isFinite || s < 0) return '0:00';
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = (s % 60).floor();
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}' : '$m:${sec.toString().padLeft(2, '0')}';
}

bool _isArabic(String t) => RegExp(r'[\u0600-\u06FF]').hasMatch(t);

/// Our own video player for uploaded videos, the same design as the website's
/// (components/CustomVideoPlayer.js): controls on a brown deck under the
/// picture (over it in full screen), waveform timeline, 10 second jumps (also
/// by double-tapping the sides), speed, repeat a part, saved moments, sleep
/// timer, share at this moment, up next, and Picture-in-Picture when the app
/// is left. Plays the saved copy when the video is on the phone.
class AefVideoPlayer extends StatefulWidget {
  const AefVideoPlayer({
    super.key,
    required this.url,
    required this.mediaKey,
    required this.title,
    this.localPath,
    this.poster,
    this.shareUrl,
    this.next,
    this.start = 0,
    this.aspectRatio = 16 / 9,
    this.compact = false,
    this.onBeforePlay,
    this.overlay,
  });

  final String url;
  final String? localPath;

  /// Same key as the website (the /api/video/... address), so the waveform
  /// looks the same and saved places stay per video.
  final String mediaKey;
  final String title;
  final String? poster;

  /// The website page, shared with ?t=seconds.
  final String? shareUrl;
  final VideoNext? next;

  /// Seconds to start from (a shared ?t= link).
  final int start;
  final double aspectRatio;

  /// Only the main controls (no tools row), e.g. the Admin app's preview.
  final bool compact;

  /// Called before the video starts. By default the app's audio player is
  /// paused (when there is one), so only one thing plays at a time.
  final Future<void> Function()? onBeforePlay;

  /// Drawn over the picture only (not the controls), e.g. the Admin app's imprint preview.
  final Widget? overlay;

  @override
  State<AefVideoPlayer> createState() => _AefVideoPlayerState();
}

class _AefVideoPlayerState extends State<AefVideoPlayer> with WidgetsBindingObserver {
  VideoPlayerController? _c;
  final _redraw = ChangeNotifier();
  bool _failed = false;
  bool _fullscreen = false;
  bool _show = true;
  Timer? _hide;
  String _panel = '';
  double? _a, _b; // part being repeated
  List<int> _moments = [];
  ({int mode, DateTime at}) _sleep = (mode: 0, at: DateTime(0));
  int _countdown = 0;
  Timer? _countTimer;
  bool _ended = false;
  bool _wasPlaying = false;
  double _resumedAt = 0;
  double? _bubble;
  ({String text, String side})? _toast;
  Timer? _toastTimer;
  DateTime _lastTap = DateTime(0);
  String _lastSide = '';
  Timer? _tapTimer;
  int _retries = 0;
  DateTime _lastSave = DateTime(0);
  bool _canPip = false;
  SharedPreferences? _prefs;

  String get _posKey => 'vpos:${widget.mediaKey}';
  String get _momentsKey => 'vmoments:${widget.mediaKey}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Pip.available().then((v) => _set(() => _canPip = v));
    _open();
  }

  void _set(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    _redraw.notifyListeners();
  }

  Future<void> _open({double? at}) async {
    _prefs ??= await SharedPreferences.getInstance();
    if (!mounted) return;
    if (widget.onBeforePlay != null) {
      await widget.onBeforePlay!();
    } else {
      final audio = context.getInheritedWidgetOfExactType<AppScope>()?.player.player;
      if (audio != null && audio.playing) await audio.pause();
    }
    if (!mounted) return;
    final path = widget.localPath;
    final opts = VideoPlayerOptions(allowBackgroundPlayback: true);
    final c = path != null && kIsWeb
        ? VideoPlayerController.networkUrl(Uri.parse(path), videoPlayerOptions: opts) // iPhone (web): a saved copy
        : path != null && File(path).existsSync() ? VideoPlayerController.file(File(path), videoPlayerOptions: opts) : VideoPlayerController.networkUrl(Uri.parse(widget.url), videoPlayerOptions: opts);
    _set(() {
      _failed = false;
      _moments = [for (final x in (jsonDecode(_prefs!.getString(_momentsKey) ?? '[]') as List)) (x as num).toInt()];
    });
    try {
      await c.initialize();
    } catch (_) {
      await c.dispose();
      if (_retries < 2) {
        _retries++;
        return _open(at: at);
      }
      _set(() => _failed = true);
      return;
    }
    if (!mounted) {
      await c.dispose();
      return;
    }
    final rate = _prefs!.getDouble(_rateKey) ?? 1;
    await c.setPlaybackSpeed(_speeds.contains(rate) ? rate : 1);
    var startAt = at ?? widget.start.toDouble();
    if (at == null && startAt <= 0) {
      final saved = _prefs!.getDouble(_posKey) ?? 0;
      if (saved > 5) _resumedAt = startAt = saved;
    }
    if (startAt > 0) await c.seekTo(Duration(milliseconds: (startAt * 1000).round()));
    c.addListener(_onTick);
    final old = _c;
    _set(() => _c = c);
    if (old != null) {
      old.removeListener(_onTick);
      await old.dispose();
    }
    await c.play();
    _poke();
  }

  double get _time => (_c?.value.position.inMilliseconds ?? 0) / 1000;
  double get _duration => (_c?.value.duration.inMilliseconds ?? 0) / 1000;
  bool get _playing => _c?.value.isPlaying ?? false;

  void _onTick() {
    final c = _c;
    if (c == null || !mounted) return;
    final v = c.value;
    if (v.hasError && !_failed) {
      // Links to the file expire after some hours: open it again at the same place.
      final at = _time;
      if (_retries < 2) {
        _retries++;
        _open(at: at);
      } else {
        _set(() => _failed = true);
      }
      return;
    }
    if (v.isPlaying) _retries = 0;
    if (v.isPlaying != _wasPlaying) {
      _wasPlaying = v.isPlaying;
      Pip.arm(c, v.isPlaying);
      if (!v.isPlaying) _save();
    }
    final t = _time;
    if (v.isPlaying && _b != null && t >= _b!) c.seekTo(Duration(milliseconds: (_a! * 1000).round()));
    if (_sleep.mode > 0 && DateTime.now().isAfter(_sleep.at)) {
      c.pause();
      _sleep = (mode: 0, at: DateTime(0));
    }
    final ended = _duration > 0 && v.position >= v.duration && !v.isPlaying;
    if (ended && !_ended) _finished();
    if (DateTime.now().difference(_lastSave).inSeconds >= 5 && v.isPlaying) _save();
    _set(() {});
  }

  void _finished() {
    _ended = true;
    _show = true;
    _prefs?.remove(_posKey);
    if (_sleep.mode == -1) {
      _sleep = (mode: 0, at: DateTime(0));
    } else if (widget.next != null) {
      _countdown = _nextSeconds;
      _countTimer?.cancel();
      _countTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return t.cancel();
        if (_countdown <= 1) {
          t.cancel();
          _set(() => _countdown = 0);
          _closeFullscreen();
          widget.next!.onPlay();
        } else {
          _set(() => _countdown--);
        }
      });
    }
  }

  void _save() {
    _lastSave = DateTime.now();
    final t = _time, d = _duration;
    if (d > 0 && t > 5 && t < d - 15) {
      _prefs?.setDouble(_posKey, t);
    } else if (d > 0 && t >= d - 15) {
      _prefs?.remove(_posKey);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // In the small window Android only pauses the app; when it is really
    // closed (or there is no small window) the video stops with it.
    if (state == AppLifecycleState.paused && !Pip.active.value) {
      _c?.pause();
      _save();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _save();
    _hide?.cancel();
    _toastTimer?.cancel();
    _tapTimer?.cancel();
    _countTimer?.cancel();
    final c = _c;
    if (c != null) {
      Pip.release(c);
      c.removeListener(_onTick);
      c.dispose();
    }
    _redraw.dispose();
    super.dispose();
  }

  // ---- actions ---------------------------------------------------------------
  void _poke() {
    _set(() => _show = true);
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () => _set(() => _show = false));
  }

  void _say(String text, [String side = '']) {
    _set(() => _toast = (text: text, side: side));
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 1400), () => _set(() => _toast = null));
  }

  void _seek(double t) {
    final c = _c;
    if (c == null) return;
    final to = t.clamp(0, _duration > 0 ? _duration : t).toDouble();
    c.seekTo(Duration(milliseconds: (to * 1000).round()));
    _countTimer?.cancel();
    _set(() {
      _ended = false;
      _countdown = 0;
    });
  }

  void _jump(int by) {
    if (_c == null) return;
    _seek(_time + by);
    _say('${by > 0 ? '+' : '−'}${by.abs()} seconds', by > 0 ? 'right' : 'left');
    _poke();
  }

  void _toggle() {
    final c = _c;
    if (c == null) return;
    if (_ended) {
      _startOver();
    } else if (_playing) {
      c.pause();
    } else {
      c.play();
    }
    _poke();
  }

  void _startOver() {
    _seek(0);
    _resumedAt = 0;
    _prefs?.remove(_posKey);
    _c?.play();
  }

  void _onStage(TapUpDetails d, double width) {
    final x = d.localPosition.dx / width;
    final side = x < 0.35 ? 'left' : (x > 0.65 ? 'right' : '');
    final now = DateTime.now();
    if (side.isNotEmpty && side == _lastSide && now.difference(_lastTap).inMilliseconds < 320) {
      _tapTimer?.cancel();
      _lastTap = now;
      _jump(side == 'right' ? 10 : -10);
      return;
    }
    void act() {
      if (_fullscreen && _playing) {
        if (_show) {
          _hide?.cancel();
          _set(() => _show = false);
        } else {
          _poke();
        }
      } else {
        _toggle();
      }
    }

    _tapTimer?.cancel();
    _lastTap = now;
    _lastSide = side;
    if (side.isEmpty) {
      act();
    } else {
      _tapTimer = Timer(const Duration(milliseconds: 330), act);
    }
  }

  void _rate(double r) {
    _c?.setPlaybackSpeed(r);
    _prefs?.setDouble(_rateKey, r);
    _set(() {});
  }

  void _keepMoments(List<int> list) {
    _set(() => _moments = list);
    list.isEmpty ? _prefs?.remove(_momentsKey) : _prefs?.setString(_momentsKey, jsonEncode(list));
  }

  void _addMoment() {
    final t = _time.floor();
    if (!_moments.any((m) => (m - t).abs() < 2)) _keepMoments(([..._moments, t]..sort()).take(50).toList());
    _say('Saved ${fmtTime(t.toDouble())}');
  }

  void _setStart() => _set(() {
    _a = _time;
    if (_b != null && _b! <= _time + 1) _b = null;
  });

  void _setEnd() {
    final a = _a ?? 0;
    if (_time > a + 1) {
      _set(() {
        _a = a;
        _b = _time;
      });
      _seek(a);
      _c?.play();
    } else {
      _say('Move further on first');
    }
  }

  void _repeatLast() {
    final a = math.max(0.0, _time - 30);
    _set(() {
      _a = a;
      _b = math.max(_time, a + 2);
    });
    _seek(a);
    _c?.play();
  }

  void _chooseSleep(int mode) {
    _set(() {
      _sleep = (mode: mode, at: mode > 0 ? DateTime.now().add(Duration(minutes: mode)) : DateTime(0));
      _panel = '';
    });
    if (mode != 0) _say(mode > 0 ? 'Stops in $mode minutes' : 'Stops at the end');
  }

  Future<void> _share() async {
    final base = widget.shareUrl;
    if (base == null) return;
    final t = _time;
    final url = t > 5 ? '$base?t=${t.floor()}' : base;
    await SharePlus.instance.share(ShareParams(text: '${t > 5 ? '${widget.title} (from ${fmtTime(t)})' : widget.title}\n$url'));
  }

  Future<void> _pip() async {
    final c = _c;
    if (c == null) return;
    if (!_playing) await c.play();
    final ok = await Pip.enter(c);
    if (!ok) _say('The small window is not available');
  }

  Future<void> _openFullscreen() async {
    final c = _c;
    if (c == null || _fullscreen) return;
    _set(() {
      _fullscreen = true;
      _panel = '';
    });
    final wide = c.value.aspectRatio >= 1;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (wide) await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    if (!mounted) return;
    await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        pageBuilder: (context, _, _) => Scaffold(
          backgroundColor: Colors.black,
          body: ListenableBuilder(listenable: _redraw, builder: (context, _) => _picture(context, full: true)),
        ),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
    await SystemChrome.setPreferredOrientations(const []);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _set(() => _fullscreen = false);
  }

  void _closeFullscreen() {
    if (_fullscreen && mounted) Navigator.of(context, rootNavigator: true).maybePop();
  }

  // ---- layout ------------------------------------------------------------------
  bool get _visible => _show || !_playing || _panel.isNotEmpty;

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.ltr, child: _build(context));

  // Controls read left to right in every menu language.
  Widget _build(BuildContext context) {
    // The player takes the video's own shape (same rule as the website): the file's size first,
    // then the player's once it knows. Portrait and square videos get a narrower, centred card.
    final raw = (_c?.value.isInitialized ?? false) ? _c!.value.aspectRatio : widget.aspectRatio;
    final r = raw.isFinite && raw > 0 ? raw.clamp(9 / 16, 16 / 9).toDouble() : 16 / 9;
    final card = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _deck,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(aspectRatio: r, child: _fullscreen ? const ColoredBox(color: Colors.black) : _picture(context, full: false)),
          Container(
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_deckTop, _deck])),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: _deckBody(full: false),
          ),
        ],
      ),
    );
    if (r >= 1.2) return card;
    return LayoutBuilder(builder: (context, box) {
      final want = math.max(320.0, MediaQuery.sizeOf(context).height * 0.68 * r);
      return Center(child: SizedBox(width: math.min(box.maxWidth, want), child: card));
    });
  }

  Widget _picture(BuildContext context, {required bool full}) {
    final c = _c;
    final ready = c != null && c.value.isInitialized;
    final waiting = ready && c.value.isBuffering && _playing;
    final show = _visible;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.black),
          if (!ready && widget.poster != null) Opacity(opacity: 0.6, child: Img(widget.poster)),
          if (ready) Center(child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c))),
          if (widget.overlay != null) IgnorePointer(child: widget.overlay),
          GestureDetector(behavior: HitTestBehavior.opaque, onTapUp: (d) => _onStage(d, box.maxWidth)),
          if ((!ready || waiting) && !_failed) const IgnorePointer(child: Center(child: _Loading())),
          if (_failed) _failedView(),
          if (ready && !_playing && !_failed && !_ended && !full)
            IgnorePointer(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.25),
                child: Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(color: Brand.gold, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Brand.gold.withValues(alpha: 0.28), spreadRadius: 10)]),
                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 40),
                  ),
                ),
              ),
            ),
          if (_resumedAt > 5 && ready && _time - _resumedAt < 8 && _time >= _resumedAt - 1)
            Positioned(
              left: 12,
              bottom: full ? null : 12,
              top: full ? 70 : null,
              child: Container(
                height: 40,
                padding: const EdgeInsets.only(left: 16, right: 6),
                decoration: BoxDecoration(color: _deck.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(30)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Continuing from ${fmtTime(_resumedAt)}', style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                    TextButton(
                      onPressed: _startOver,
                      child: const Text('Start over', style: TextStyle(color: _soft, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
            ),
          if (_toast != null) _toastView(_toast!),
          if (_ended && widget.next != null && _countdown > 0) _upNext(widget.next!),
          if (full) ...[
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: show ? 1 : 0,
                  duration: const Duration(milliseconds: 300),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(22, 16, 80, 40),
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent])),
                    child: _titleText(),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                ignoring: !show,
                child: AnimatedOpacity(
                  opacity: show ? 1 : 0,
                  duration: const Duration(milliseconds: 300),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(22, 60, 22, 14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black.withValues(alpha: 0.9), Colors.black.withValues(alpha: 0.6), Colors.transparent]),
                    ),
                    child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: _deckBody(full: true))),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _titleText() {
    final ar = _isArabic(widget.title);
    return Text(
      widget.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      textAlign: ar ? TextAlign.right : TextAlign.left,
      style: ar ? const TextStyle(fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white) : agencyStyle(16, color: Colors.white, height: 1.35),
    );
  }

  Widget _failedView() => ColoredBox(
    color: _deck.withValues(alpha: 0.95),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.warning_amber_rounded, color: Brand.gold, size: 32),
            const SizedBox(height: 10),
            const Text("This video can't be played right now. Check your connection.", textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 14)),
            const SizedBox(height: 12),
            _Chip(
              'Try again',
              on: true,
              onTap: () {
                _retries = 0;
                _open(at: _time);
              },
            ),
          ],
        ),
      ),
    ),
  );

  Widget _toastView(({String text, String side}) t) {
    final label = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: _deck.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(30)),
      child: Text(t.text, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
    );
    if (t.side.isEmpty) {
      return Positioned(left: 0, right: 0, top: 16, child: IgnorePointer(child: Center(child: label)));
    }
    final left = t.side == 'left';
    return Positioned(
      top: 0,
      bottom: 0,
      left: left ? 0 : null,
      right: left ? null : 0,
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, box) => Container(
            width: MediaQuery.sizeOf(context).width * 0.38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: left ? const BorderRadius.horizontal(right: Radius.circular(400)) : const BorderRadius.horizontal(left: Radius.circular(400)),
            ),
            alignment: Alignment.center,
            child: label,
          ),
        ),
      ),
    );
  }

  Widget _upNext(VideoNext n) {
    final ar = _isArabic(n.title);
    return ColoredBox(
      color: _deck.withValues(alpha: 0.95),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            if (n.image != null)
              Expanded(
                flex: 38,
                child: AspectRatio(aspectRatio: 16 / 9, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Img(n.image))),
              ),
            if (n.image != null) const SizedBox(width: 14),
            Expanded(
              flex: 62,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Up next in $_countdown', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(
                    n.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                    style: ar ? const TextStyle(fontFamily: 'Tajawal', fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white, height: 1.2) : agencyStyle(20, color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Chip(
                        'Play now',
                        on: true,
                        onTap: () {
                          _countTimer?.cancel();
                          _closeFullscreen();
                          n.onPlay();
                        },
                      ),
                      _Chip(
                        'Cancel',
                        onTap: () {
                          _countTimer?.cancel();
                          _set(() => _countdown = 0);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _deckBody({required bool full}) {
    final ready = _c?.value.isInitialized ?? false;
    final rate = _c?.value.playbackSpeed ?? 1;
    final repeating = _b != null;
    final sleepLeft = _sleep.mode > 0 ? math.max(1, (_sleep.at.difference(DateTime.now()).inSeconds / 60).ceil()) : 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_panel.isNotEmpty) _panelView(full: full, rate: rate),
        _Timeline(
          seed: widget.mediaKey,
          time: _time,
          duration: _duration,
          buffered: _buffered(),
          a: _a,
          b: _b,
          moments: _moments,
          bubble: _bubble,
          enabled: ready,
          onScrub: (t) => _set(() => _bubble = t),
          onCommit: (t) {
            _set(() => _bubble = null);
            _seek(t);
          },
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(fmtTime(_bubble ?? _time), style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()])),
            Text(_duration > 0 ? '−${fmtTime(math.max(0, _duration - (_bubble ?? _time)))}' : '', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  if (_canPip) _RoundIcon(Icons.picture_in_picture_alt_rounded, label: 'Play in a small window', onTap: ready ? _pip : null),
                  if (full)
                    _TextButtonIcon(
                      icon: Icons.speed_rounded,
                      text: '${_fmtRate(rate)}×',
                      on: rate != 1 || _panel == 'speed',
                      onTap: () => _set(() => _panel = _panel == 'speed' ? '' : 'speed'),
                    ),
                ],
              ),
            ),
            _RoundIcon(Icons.replay_10_rounded, size: 30, box: 48, label: 'Back 10 seconds', onTap: ready ? () => _jump(-10) : null),
            const SizedBox(width: 12),
            _PlayButton(ended: _ended, playing: _playing, onTap: ready ? _toggle : null),
            const SizedBox(width: 12),
            _RoundIcon(Icons.forward_10_rounded, size: 30, box: 48, label: 'Forward 10 seconds', onTap: ready ? () => _jump(10) : null),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: _RoundIcon(full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded, label: full ? 'Exit full screen' : 'Full screen', onTap: full ? _closeFullscreen : (ready ? _openFullscreen : null)),
              ),
            ),
          ],
        ),
        if (!full && !widget.compact) ...[
          const SizedBox(height: 10),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.1)),
          const SizedBox(height: 6),
          Row(
            children: [
              _Tool(Icons.speed_rounded, 'Speed', value: rate != 1 ? '${_fmtRate(rate)}×' : '', on: rate != 1, open: _panel == 'speed', onTap: () => _set(() => _panel = _panel == 'speed' ? '' : 'speed')),
              _Tool(Icons.repeat_rounded, 'Repeat', value: repeating ? 'On' : '', on: _a != null, open: _panel == 'repeat', onTap: () => _set(() => _panel = _panel == 'repeat' ? '' : 'repeat')),
              _Tool(Icons.bookmark_border_rounded, 'Moments', value: _moments.isEmpty ? '' : '${_moments.length}', on: _moments.isNotEmpty, open: _panel == 'moments', onTap: () => _set(() => _panel = _panel == 'moments' ? '' : 'moments')),
              _Tool(Icons.bedtime_outlined, 'Sleep', value: sleepLeft > 0 ? '${sleepLeft}m' : (_sleep.mode == -1 ? 'End' : ''), on: _sleep.mode != 0, open: _panel == 'sleep', onTap: () => _set(() => _panel = _panel == 'sleep' ? '' : 'sleep')),
              _Tool(Icons.share_outlined, 'Share', onTap: widget.shareUrl == null ? null : _share),
            ],
          ),
        ],
      ],
    );
  }

  double _buffered() {
    final r = _c?.value.buffered;
    if (r == null || r.isEmpty) return 0;
    return r.last.end.inMilliseconds / 1000;
  }

  static String _fmtRate(double r) => r == r.roundToDouble() ? r.toStringAsFixed(0) : '$r';

  Widget _panelView({required bool full, required double rate}) {
    const titles = {'speed': 'Speed', 'repeat': 'Repeat a part', 'moments': 'Saved moments', 'sleep': 'Sleep timer'};
    Widget body;
    switch (_panel) {
      case 'speed':
        body = Wrap(spacing: 8, runSpacing: 8, children: [for (final r in _speeds) _Chip('${_fmtRate(r)}×', on: rate == r, onTap: () => _rate(r))]);
      case 'sleep':
        body = Wrap(spacing: 8, runSpacing: 8, children: [for (final (m, t) in _sleeps) _Chip(t, on: _sleep.mode == m, onTap: () => _chooseSleep(m))]);
      case 'repeat':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Good for learning a verse or a du'a. Play to the start and tap Start here, then do the same at the end.",
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5, height: 1.35),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Chip(_a != null ? 'From ${fmtTime(_a!)}' : 'Start here', on: _a != null, onTap: _setStart),
                _Chip(_b != null ? 'To ${fmtTime(_b!)}' : 'End here', on: _b != null, onTap: _a == null ? null : _setEnd),
                if (_a == null)
                  _Chip('Last 30 seconds', onTap: _repeatLast)
                else
                  _Chip(
                    'Stop repeating',
                    onTap: () => _set(() {
                      _a = null;
                      _b = null;
                    }),
                  ),
              ],
            ),
          ],
        );
      default:
        body = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Chip('Save ${fmtTime(_time)}', on: true, icon: Icons.add_rounded, onTap: _addMoment),
            for (final m in _moments)
              Container(
                height: 40,
                padding: const EdgeInsets.only(left: 14),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(30)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () {
                        _seek(m.toDouble());
                        _c?.play();
                      },
                      child: Text(fmtTime(m.toDouble()), style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _keepMoments(_moments.where((x) => x != m).toList()),
                      icon: Icon(Icons.close_rounded, size: 15, color: Colors.white.withValues(alpha: 0.5)),
                    ),
                  ],
                ),
              ),
            if (_moments.isEmpty)
              SizedBox(
                width: double.infinity,
                child: Text('Save a point you want to come back to. It stays on this phone.', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5)),
              ),
          ],
        );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: full ? _deck.withValues(alpha: 0.95) : Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(titles[_panel] ?? '', style: agencyStyle(18, color: Colors.white, height: 1))),
              _RoundIcon(Icons.close_rounded, size: 18, box: 36, label: 'Close', onTap: () => _set(() => _panel = '')),
            ],
          ),
          const SizedBox(height: 8),
          body,
        ],
      ),
    );
  }
}

class _Loading extends StatefulWidget {
  const _Loading();
  @override
  State<_Loading> createState() => _LoadingState();
}

class _LoadingState extends State<_Loading> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: 80,
    height: 80,
    decoration: BoxDecoration(color: _deck.withValues(alpha: 0.8), shape: BoxShape.circle),
    child: Stack(
      alignment: Alignment.center,
      children: [
        RotationTransition(
          turns: _spin,
          child: const SizedBox(width: 80, height: 80, child: CircularProgressIndicator(value: 0.25, strokeWidth: 3, color: Brand.gold, backgroundColor: Color(0x26FFFFFF))),
        ),
        SizedBox(width: 36, height: 40, child: CustomPaint(painter: LionPainter(draw: 0, fill: 1, fillColor: Brand.gold))),
      ],
    ),
  );
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.ended, required this.playing, required this.onTap});
  final bool ended;
  final bool playing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: ended ? 'Play again' : (playing ? 'Pause' : 'Play'),
    child: Opacity(
      opacity: onTap == null ? 0.6 : 1,
      child: Material(
        color: Brand.gold,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Brand.gold.withValues(alpha: 0.55), blurRadius: 24, offset: const Offset(0, 8), spreadRadius: -6)]),
            child: Icon(ended ? Icons.replay_rounded : (playing ? Icons.pause_rounded : Icons.play_arrow_rounded), color: Colors.white, size: 34),
          ),
        ),
      ),
    ),
  );
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon(this.icon, {required this.label, required this.onTap, this.size = 22, this.box = 44});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final double box;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: box, height: box, child: Icon(icon, size: size, color: Colors.white.withValues(alpha: 0.9))),
        ),
      ),
    ),
  );
}

class _TextButtonIcon extends StatelessWidget {
  const _TextButtonIcon({required this.icon, required this.text, required this.on, required this.onTap});
  final IconData icon;
  final String text;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = on ? _soft : Colors.white.withValues(alpha: 0.9);
    return InkWell(
      borderRadius: BorderRadius.circular(30),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 6),
            Text(text, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool(this.icon, this.label, {required this.onTap, this.value = '', this.on = false, this.open = false});
  final IconData icon;
  final String label;
  final String value;
  final bool on;
  final bool open;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final color = on ? _soft : Colors.white.withValues(alpha: 0.9);
    return Expanded(
      child: Material(
        color: open ? Colors.white.withValues(alpha: 0.1) : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 19, color: color),
                    if (value.isNotEmpty) ...[const SizedBox(width: 3), Text(value, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700))],
                  ],
                ),
                const SizedBox(height: 4),
                Text(label, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {required this.onTap, this.on = false, this.icon});
  final String text;
  final bool on;
  final IconData? icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.4 : 1,
    child: Material(
      color: on ? Brand.gold : Colors.white.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: EdgeInsets.only(left: icon != null ? 12 : 16, right: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 17, color: Colors.white), const SizedBox(width: 6)],
              Text(text, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Waveform timeline: gold up to the play head, lighter where loaded,
/// diamonds for saved moments, a gold band for the repeated part.
class _Timeline extends StatefulWidget {
  const _Timeline({
    required this.seed,
    required this.time,
    required this.duration,
    required this.buffered,
    required this.a,
    required this.b,
    required this.moments,
    required this.bubble,
    required this.enabled,
    required this.onScrub,
    required this.onCommit,
  });
  final String seed;
  final double time;
  final double duration;
  final double buffered;
  final double? a;
  final double? b;
  final List<int> moments;
  final double? bubble;
  final bool enabled;
  final ValueChanged<double> onScrub;
  final ValueChanged<double> onCommit;

  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  List<double> _bars = const [];
  int _count = 0;

  double _at(Offset p, double width) => (p.dx / width).clamp(0.0, 1.0) * widget.duration;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      final n = (w / 5.5).floor().clamp(40, 170);
      if (n != _count) {
        _count = n;
        _bars = barsFor(widget.seed, n);
      }
      final shown = widget.bubble ?? widget.time;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: widget.enabled ? (d) => widget.onScrub(_at(d.localPosition, w)) : null,
        onHorizontalDragUpdate: widget.enabled ? (d) => widget.onScrub(_at(d.localPosition, w)) : null,
        onHorizontalDragEnd: widget.enabled ? (_) => widget.onCommit(widget.bubble ?? widget.time) : null,
        onTapUp: widget.enabled ? (d) => widget.onCommit(_at(d.localPosition, w)) : null,
        child: SizedBox(
          height: 44,
          width: w,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _BarsPainter(bars: _bars, time: shown, duration: widget.duration, buffered: widget.buffered, a: widget.a, b: widget.b, moments: widget.moments),
                ),
              ),
              if (widget.bubble != null)
                Positioned(
                  top: -30,
                  left: (widget.duration > 0 ? (widget.bubble! / widget.duration) * w : 0).clamp(28.0, math.max(28.0, w - 28)) - 28,
                  child: Container(
                    width: 56,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    alignment: Alignment.center,
                    child: Text(fmtTime(widget.bubble!), style: const TextStyle(color: Brand.brownDark, fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({required this.bars, required this.time, required this.duration, required this.buffered, required this.a, required this.b, required this.moments});
  final List<double> bars;
  final double time;
  final double duration;
  final double buffered;
  final double? a;
  final double? b;
  final List<int> moments;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double t) => duration > 0 ? (t / duration).clamp(0.0, 1.0) * size.width : 0;
    if (a != null && b != null) {
      final r = RRect.fromLTRBR(x(a!), 0, x(b!), size.height, const Radius.circular(6));
      canvas.drawRRect(r, Paint()..color = Brand.gold.withValues(alpha: 0.2));
      canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Brand.gold.withValues(alpha: 0.5),
      );
    }
    final n = bars.length;
    if (n > 0) {
      const gap = 2.0;
      final bw = (size.width - gap * (n - 1)) / n;
      for (var i = 0; i < n; i++) {
        final t = ((i + 0.5) / n) * duration;
        final color = duration > 0 && t <= time
            ? Brand.gold
            : (duration > 0 && t <= buffered ? Colors.white.withValues(alpha: 0.45) : Colors.white.withValues(alpha: 0.2));
        final h = size.height * bars[i] * 0.72;
        final left = i * (bw + gap);
        canvas.drawRRect(RRect.fromLTRBR(left, (size.height - h) / 2, left + bw, (size.height + h) / 2, Radius.circular(bw / 2)), Paint()..color = color);
      }
    }
    for (final m in moments) {
      canvas.save();
      canvas.translate(x(m.toDouble()), 4);
      canvas.rotate(math.pi / 4);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -4, 8, 8), const Radius.circular(2)), Paint()..color = _soft);
      canvas.restore();
    }
    final px = x(time);
    final head = RRect.fromLTRBR(px - 1.5, 2, px + 1.5, size.height - 2, const Radius.circular(2));
    canvas.drawRRect(head.inflate(3), Paint()..color = Brand.gold.withValues(alpha: 0.45));
    canvas.drawRRect(head, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_BarsPainter o) => true;
}
