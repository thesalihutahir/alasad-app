import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/theme.dart';
import '../api.dart';
import '../live.dart';
import '../live_stage.dart';
import '../recordings.dart';
import '../uploads.dart';
import '../video_upload.dart';
import 'editor_screen.dart';
import 'kit.dart';
import 'live_preview.dart';
import 'recordings_screen.dart';
import 'scope.dart';
import '../errors.dart';
import 'live_audience.dart';

const _red = Color(0xFFD7372B);
const _amber = Color(0xFFC8891C);
const _scrim = Color(0x8C140F09);

const _langs = [('en', 'English', null), ('ha', 'Hausa', null), ('ar', 'العربية', null)];

/// Go live, in the way of PRISM Live: the camera fills the screen from the start, the
/// screen turns with the phone (even with rotation lock on) so the shape of the live
/// follows the phone, and it locks the moment the live starts. Controls float on the
/// picture: close, the Facebook state and settings at the top; flip, mic, lower third,
/// logo and Studio down the side; the title and the red Go live button at the bottom.
/// After the live: the summary and Save to website.
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

enum _Phase { loading, ready, onAir, ending, ended }

class _LiveScreenState extends State<LiveScreen> with WidgetsBindingObserver {
  final _engine = LiveEngine();
  late final LiveService _svc = LiveService(AdminScope.read(context));
  LiveSettings? _s;
  _Phase _phase = _Phase.loading;
  String? _error;
  bool _needsPermission = false;
  int? _texture;
  int _recordHeight = liveHeight;
  bool _portrait = false;
  bool _reopening = false;

  final _title = TextEditingController();
  final _name = TextEditingController();
  final _topic = TextEditingController();
  final _tag = TextEditingController();
  bool _showTag = false;
  final _videoUrl = TextEditingController();
  String _lang = 'en';
  bool _showLower = true;
  bool _showLogo = true;
  bool _showOnSite = true;
  bool _notify = true;

  /// A private test: hidden from everyone on Facebook, the Page included; nothing in our app, no notification.
  bool _test = false;

  /// Where this live goes (Facebook always first), keys typed for this live only, and each one's state.
  Set<String> _platforms = {'facebook'};
  final Map<String, LiveTarget> _once = {};
  final Map<String, String> _tStates = {};
  List<LiveTarget> _targets = const [];
  List<String> get _chosen => [
    for (final (id, _) in livePlatforms)
      if (_platforms.contains(id)) id,
  ];

  /// Recording only, with no live and no internet: the same studio, run from this phone alone.
  bool _offline = false;

  late final LiveStage _stage = LiveStage(_engine);
  List<LiveMedia> _media = [];
  StageSettings _st = StageSettings();

  /// The picture being moved or resized on the screen, and where it started.
  LiveMedia? _picked;
  MediaPlace? _pickStart;
  Timer? _pickTimer;
  AudienceFeed? _aud;

  // Never lose a programme: once recording, the phone keeps recording whatever happens to the
  // connection, and keeps trying Facebook by itself.
  Timer? _retryTimer;
  int _retryCount = 0;
  bool _autoRetrying = false;

  /// Another admin ended the live, or Facebook never accepted it: no longer sending, still recording.
  bool _streamOff = false;
  String _streamOffWhy = '';

  // Pinch to zoom.
  double _zoom = 1, _zoomMin = 1, _zoomMax = 1, _zoomStart = 1;
  DateTime _zoomShownUntil = DateTime(0);
  DateTime _zoomSent = DateTime(0);
  Timer? _recTicker;

  /// During a private test: whether Facebook receives the picture (null: not known yet).
  bool? _fbReceiving;

  /// The phone's own connection to Facebook, in words, for the Test check sheet.
  final _phoneState = ValueNotifier<String>('not started');
  int _ticks = 0;
  // Every live is recorded on the phone; there is no switch to turn it off (owner, 23 Dec).
  final bool _record = true;
  Recording? _rec;
  String _galleryNote = '';
  int _free = -1;
  bool _starting = false;

  StreamSubscription<Map<String, dynamic>>? _sub;
  String _conn = ''; // connecting, live, retrying, failed
  String _reason = '';
  DateTime? _startedAt;
  Duration _elapsed = Duration.zero;
  Timer? _clock;
  int _bps = 0;
  String _throughput = '';
  int _recordBytes = 0;
  bool _muted = false;
  bool _serverOk = false;

  /// Why the website was not told about the live; shown until it works.
  String? _statusProblem;
  Timer? _poll;
  int _rev = -1;
  LiveOverlay _shown = const LiveOverlay();
  Timer? _overlayDebounce;
  String _lastEditor = '';
  bool _statusOpen = false;
  Orientation? _lastOrientation;

  // After the live
  String? _path;
  int _bytes = 0;
  Duration _length = Duration.zero;
  String _quality = 'small';
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _engine.orientation('sensor');
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
    for (final c in [_name, _topic, _tag]) {
      c.addListener(_overlayChanged);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _clock?.cancel();
    _poll?.cancel();
    _overlayDebounce?.cancel();
    _recTicker?.cancel();
    _pickTimer?.cancel();
    _aud?.dispose();
    _retryTimer?.cancel();
    _stage.dispose();
    if (_phase == _Phase.onAir) {
      // Leaving during a live: the recording is closed, then copied to the Gallery like any other.
      _engine
          .stop()
          .then((_) {
            Recordings.active = null;
            return Recordings.backupAll();
          })
          .catchError((Object _) {});
      if (!_offline) _svc.status('ended', title: _title.text.trim(), test: _test).catchError((Object _) => false);
    }
    // After the live everything was already let go (see _finish); doing it again here would
    // close the camera of a new live opened with "Go live again".
    if (_phase != _Phase.ended) {
      _engine.foreground(false);
      _engine.close();
      _engine.keepScreenOn(false);
      _engine.orientation('free');
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    for (final c in [_title, _name, _topic, _tag, _videoUrl]) {
      c.dispose();
    }
    _phoneState.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Before the live the camera is let go when the app is left, and taken again on return.
    // During the live the "You are live" service keeps camera, microphone and stream going.
    if (_phase != _Phase.ready) return;
    if (state == AppLifecycleState.paused) {
      _engine.close();
      if (mounted) setState(() => _texture = null);
    } else if (state == AppLifecycleState.resumed && _texture == null && !_needsPermission && _error == null) {
      _openCamera();
    }
  }

  Future<void> _init() async {
    try {
      final s = await _svc.load(offlineOk: true);
      _media = await LiveMediaStore.load();
      _st = await StageSettings.load();
      final prefs = await SharedPreferences.getInstance();
      _test = prefs.getBool('live_test') ?? false;
      _platforms = {
        'facebook',
        for (final (id, _) in livePlatforms)
          if (id != 'facebook' && s.destinations[id]?['on'] == true) id,
      };
      if (s.destinations['facebook']?['on'] == false && _platforms.length > 1) _platforms.remove('facebook');
      // No internet: only an offline recording is possible (with everything kept on this phone).
      _offline = (prefs.getBool('live_offline') ?? false) || s.offline;
      final last = prefs.getString('live_last');
      if (last != null) {
        final parts = last.split('\u0001');
        if (parts.length == 4) {
          _title.text = parts[0];
          _name.text = parts[1];
          _topic.text = parts[2];
          _lang = const ['en', 'ha', 'ar'].contains(parts[3]) ? parts[3] : 'en';
        }
      } else if (s.speakers.isNotEmpty) {
        _useSpeaker(s.speakers.first);
      }
      if (!mounted) return;
      setState(() {
        _s = s;
        _phase = _Phase.ready;
      });
      if (!s.canGoLive) {
        // Admins who may not go live can still record offline.
        setState(() => _offline = true);
      }
      if (!await _engine.permissions()) {
        setState(() => _needsPermission = true);
        return;
      }
      _sub = _engine.events.listen(_onEvent);
      final dir = await LiveEngine.recordDir();
      _free = await LiveEngine.freeSpace(dir.path);
      await _openCamera();
    } catch (e) {
      if (mounted) {
        setState(() {
          _phase = _Phase.ready;
          _error = e is AdminApiException ? e.message : plainError(e);
        });
      }
    }
  }

  Future<void> _openCamera() async {
    if (_reopening) return;
    _reopening = true;
    try {
      liveFullHd = _st.fullHd;
      final r = await _engine.open();
      if (!mounted) return;
      setState(() {
        _texture = r.texture;
        _zoom = 1;
        _recordHeight = r.recordHeight;
        _portrait = r.portrait;
      });
      await _stage.attach(r.portrait, _overlay, _media);
      _shown = _overlay;
      unawaited(_zoomRange());
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    } finally {
      _reopening = false;
    }
  }

  /// The phone was turned before the live: start the camera again in the new shape.
  void _orientationChanged(Orientation o) {
    if (_lastOrientation == o) return;
    final first = _lastOrientation == null;
    _lastOrientation = o;
    if (first || _phase != _Phase.ready || _texture == null) return;
    final portrait = o == Orientation.portrait;
    if (portrait == _portrait) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Wait a moment so the screen has finished turning.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (mounted && _phase == _Phase.ready) _openCamera();
    });
  }

  void _useSpeaker(LiveSpeaker sp) {
    _name.text = sp.name;
    _topic.text = sp.topic;
    if (mounted) setState(() => _lang = sp.lang);
    _overlayChanged();
  }

  LiveOverlay get _overlay => LiveOverlay(showLogo: _showLogo, showLower: _showLower, name: _name.text, topic: _topic.text, lang: _lang, showTag: _showTag, tag: _tag.text);

  void _overlayChanged({bool now = false}) {
    _overlayDebounce?.cancel();
    _overlayDebounce = Timer(now ? Duration.zero : const Duration(milliseconds: 350), () => _draw(_overlay));
  }

  Future<void> _draw(LiveOverlay o) async {
    if (_texture == null) return;
    try {
      _shown = o;
      await _stage.apply(o);
      _markImprint(o);
    } catch (_) {}
  }

  /// A recording that showed the imprint at any moment carries it: the upload form then knows not
  /// to add it again, and its Gallery name says so (for the website).
  void _markImprint(LiveOverlay o) {
    final rec = _rec;
    if (rec == null || !o.showLogo || rec.meta['imprint'] == true || _phase != _Phase.onAir) return;
    unawaited(rec.update({'imprint': true}));
  }

  // ---- live ---------------------------------------------------------------------------

  void _onEvent(Map<String, dynamic> e) {
    if (!mounted) return;
    final t = '${e['type']}';
    if (t == 'target') {
      setState(() => _tStates['${e['id']}'] = '${e['state']}');
      return;
    }
    if (t != 'stats' && t != 'record') {
      final why = '${e['reason'] ?? ''}';
      _phoneState.value =
          '${switch (t) {
            'connected' => 'connected to Facebook',
            'connecting' => 'connecting to Facebook…',
            'retrying' => 'reconnecting',
            'failed' => 'connection failed',
            'auth' => 'Facebook refused the stream key',
            _ => t,
          }}${why.isNotEmpty ? ' ($why)' : ''}';
    } else if (t == 'stats' && _conn == 'live') {
      _phoneState.value = 'connected to Facebook · sending ${(((e['bps'] as num?) ?? 0) / 1000).round()} kbps';
    }
    switch (e['type']) {
      case 'connecting':
        setState(() => _conn = _conn == 'live' ? 'retrying' : 'connecting');
      case 'connected':
        HapticFeedback.mediumImpact();
        _retryTimer?.cancel();
        _retryCount = 0;
        setState(() {
          _conn = 'live';
          _startedAt ??= DateTime.now();
        });
      case 'retrying':
        setState(() {
          _conn = 'retrying';
          _reason = '${e['reason'] ?? ''}';
        });
      case 'failed':
      case 'auth':
        setState(() {
          _conn = 'failed';
          _reason = e['type'] == 'auth' ? 'Facebook did not accept the stream key.' : _plain('${e['reason'] ?? ''}');
          // The recording started with the live: count its time even if Facebook never connected.
          _startedAt ??= DateTime.now();
        });
        _scheduleRetry();
      case 'stats':
        setState(() {
          _bps = (e['bps'] as num?)?.toInt() ?? 0;
          _throughput = '${e['throughput'] ?? ''}';
          _recordBytes = (e['recordBytes'] as num?)?.toInt() ?? _recordBytes;
        });
      case 'record':
        if (e['status'] == 'error') toast(context, 'The copy on the phone stopped: ${e['reason'] ?? ''}');
    }
  }

  /// Network errors in plain words.
  String _plain(String r) {
    final l = r.toLowerCase();
    if (l.contains('timeout') || l.contains('timed out')) return 'The connection is too slow or has dropped.';
    if (l.contains('unknownhost') || l.contains('unable to resolve') || l.contains('network is unreachable')) return 'There is no internet connection.';
    if (l.contains('refused') || l.contains('reset') || l.contains('broken pipe') || l.contains('socket')) return 'Facebook closed the connection.';
    return r;
  }

  Future<void> _goLive() async {
    final s = _s;
    if (s == null || _starting || _texture == null) return;
    if (_title.text.trim().isEmpty) {
      await _editTitle();
      if (_title.text.trim().isEmpty) return;
    }
    if (!mounted) return;
    setState(() => _starting = true);
    final data = AdminScope.read(context);
    try {
      String? recordPath;
      if (_record) {
        final dir = await LiveEngine.recordDir();
        _free = await LiveEngine.freeSpace(dir.path);
        // About 2.9 GB an hour is recorded; moving it into the Gallery at the end needs the same again for a moment.
        if (_free >= 0 && _free < 4 * 1073741824) {
          if (!mounted) return;
          final go = await confirm(
            context,
            title: 'Little space left',
            message:
                'This phone has ${fmtSize(_free)} free: enough to record and keep about ${(_free / (2 * 2.9 * 1073741824) * 60).floor()} minutes. A longer recording stays safe in the app, but may not fit in the Gallery until you free some space. Go live anyway?',
            action: _offline ? 'Record' : 'Go live',
          );
          if (!go) return;
        }
        _rec = await Recordings.create(title: _title.text.trim(), lang: _lang, kind: _offline ? 'offline' : 'live', test: _test && !_offline);
        recordPath = _rec!.local.path;
        if (_shown.showLogo) await _rec!.update({'imprint': true});
      }
      var url = '';
      var refused = '';
      if (!_offline) {
        try {
          _targets = await _svc.streamTargets(s, title: _title.text.trim(), test: _test, platforms: _chosen, once: _once);
          url = _targets.first.url;
          _tStates.clear();
          if ((_svc.missing.isNotEmpty || _svc.notes.isNotEmpty) && mounted) {
            toast(context, [if (_svc.missing.isNotEmpty) 'Not sent to: ${_svc.missing.join('; ')}', ..._svc.notes].join('\n'));
          }
        } catch (e) {
          // Facebook (or the internet) refused at the start. Never lose the programme: offer to record
          // now, and keep trying Facebook in the background.
          if (recordPath == null || !mounted) rethrow;
          refused = e is AdminApiException ? e.message : plainError(e);
          final go = await confirm(
            context,
            title: 'Facebook did not start the live',
            message: '$refused\n\nRecord on this phone now? The app keeps trying Facebook and joins the live as soon as it accepts.',
            action: 'Record now',
          );
          if (!go) rethrow;
        }
      }
      // From here the shape of the live is fixed: lock the screen as it is.
      await _engine.orientation('lock');
      await _engine.keepScreenOn(true);
      await _engine.foreground(true, _title.text.trim());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('live_last', [_title.text.trim(), _name.text.trim(), _topic.text.trim(), _lang].join('\u0001'));
      if (!mounted) return;
      setState(() {
        _phase = _Phase.onAir;
        _conn = 'connecting';
        _reason = '';
        _startedAt = null;
        _recordBytes = 0;
        _streamOff = false;
        _retryCount = 0;
      });
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _startedAt != null) setState(() => _elapsed = DateTime.now().difference(_startedAt!));
      });
      Recordings.active = recordPath;
      await _engine.start(url, recordPath, targets: _targets.length > 1 ? _targets : null);
      _path = recordPath;
      // The intro plays over the first seconds of the live and the recording; the imprint's
      // animation then comes back every few minutes.
      if (!_offline && !_test) {
        // Viewers and comments from Facebook, for the broadcaster only (never drawn into the live).
        _aud?.dispose();
        _aud = AudienceFeed(_svc)..addListener(_audChanged);
        _aud!.start();
      }
      if (_st.intro) unawaited(_stage.intro(sound: _st.introSound));
      _stage.startLoop(_st.imprintEvery);
      // The recording's size is read from the file, so it keeps counting even when Facebook is not reached.
      _recTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        final p = _path;
        if (p == null || !mounted) return;
        try {
          setState(() => _recordBytes = File(p).lengthSync());
        } catch (_) {}
      });
      if (_offline) {
        // No connection to wait for: the recording starts now.
        setState(() {
          _conn = 'recording';
          _startedAt = DateTime.now();
        });
        return;
      }
      if (url.isEmpty) {
        // Recording only, for now: Facebook refused at the start. Keep trying it.
        setState(() {
          _conn = 'failed';
          _reason = refused;
          _startedAt = DateTime.now();
        });
        _scheduleRetry();
        return;
      }
      if (_svc.videoUrl.isNotEmpty) _videoUrl.text = _svc.videoUrl;
      final ok = await _reportLive(notify: _notify);
      if (!ok && _statusProblem == null && _notify && !_test && data.can('push.send')) {
        // Older website without live status: send the notification directly.
        await data.api.post('/api/admin/push', {'title': 'We are live now', 'body': _title.text.trim(), 'path': '/'}).catchError((Object _) => <String, dynamic>{});
      }
    } catch (e) {
      _clock?.cancel();
      _recTicker?.cancel();
      _stage.stopLoop();
      if (_phase == _Phase.onAir) await _engine.stop();
      await _engine.orientation('sensor');
      await _engine.foreground(false);
      await _engine.keepScreenOn(false);
      if (mounted) {
        setState(() => _phase = _Phase.ready);
        toast(context, e is AdminApiException ? e.message : (_offline ? 'Could not start recording: ${plainError(e)}' : 'Could not go live: ${plainError(e)}'));
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// Tells the website the live has started. A refusal stays on screen (not only a toast) until it works,
  /// because without it Live control, the app's live page and the private test check know nothing.
  Future<bool> _reportLive({bool notify = false}) async {
    try {
      final ok = await _svc.status('live', title: _title.text.trim(), showOnSite: _showOnSite, notify: notify, overlay: _overlay, portrait: _portrait, test: _test);
      if (!mounted) return ok;
      setState(() {
        _serverOk = ok;
        _statusProblem = ok ? null : (_test ? 'The website does not know about this test (it has no live status yet).' : null);
      });
      if (ok) _startPolling();
      return ok;
    } catch (e) {
      if (mounted) {
        setState(() => _statusProblem = 'The website did not accept the live: ${e is AdminApiException ? '${e.message}${e.code.isNotEmpty ? ' (${e.code})' : ''}' : plainError(e)}');
      }
      return false;
    }
  }

  /// Tries Facebook again: by hand (Try again) or by itself after a failure. The recording is never touched.
  Future<void> _retry({bool automatic = false}) async {
    if (_phase != _Phase.onAir || _streamOff || _autoRetrying) return;
    _retryTimer?.cancel();
    _autoRetrying = true;
    try {
      _targets = await _svc.streamTargets(_s!, title: _title.text.trim(), test: _test, platforms: _chosen, once: _once);
      if (!mounted || _phase != _Phase.onAir) return;
      setState(() => _conn = 'connecting');
      await _engine.start(_targets.first.url, null, targets: _targets.length > 1 ? _targets : null);
      await _reportLive();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _conn = 'failed';
        _reason = e is AdminApiException ? e.message : plainError(e);
      });
      if (!automatic) toast(context, _reason);
      _scheduleRetry();
    } finally {
      _autoRetrying = false;
    }
  }

  /// After 10 s, then 20, 30 … up to a minute between tries, for as long as the live lasts.
  void _scheduleRetry() {
    _retryTimer?.cancel();
    if (_phase != _Phase.onAir || _streamOff || _offline) return;
    _retryCount++;
    final wait = Duration(seconds: (10 * _retryCount).clamp(10, 60));
    _retryTimer = Timer(wait, () => _retry(automatic: true));
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final st = await _svc.state();
        if (st == null || !mounted) return;
        if (st['state'] == 'idle' && _phase == _Phase.onAir && !_streamOff) {
          // Another admin ended the live (web admin or another phone): stop sending to Facebook,
          // but keep recording until the broadcaster presses End, so the programme is never cut.
          _retryTimer?.cancel();
          await _engine.stopStream();
          _aud?.stop();
          if (!mounted) return;
          setState(() {
            _streamOff = true;
            _streamOffWhy = 'The live was ended by ${st['updatedByName'] ?? 'another admin'}.';
            _conn = 'recording';
          });
          return;
        }
        if (_test && _ticks++ % 3 == 0) {
          final p = await _svc.preview().catchError((Object _) => null);
          if (mounted && p != null && p['notFound'] != true) setState(() => _fbReceiving = p['receiving'] == true);
        }
        final logoRev = (st['logoRev'] as num?)?.toInt() ?? 0;
        if (_s != null && logoRev != _s!.logoRev) {
          // A new logo was saved (web admin or another phone): load it and redraw.
          final fresh = await _svc.load().catchError((Object _) => _s!);
          _s!
            ..logo = fresh.logo
            ..logoChip = fresh.logoChip
            ..logoRev = logoRev;
          OverlayPainter.setLogo(fresh.logo, fresh.logoChip);
          await _draw(_overlay);
        }
        final rev = (st['rev'] as num?)?.toInt() ?? 0;
        if (rev == _rev) return;
        _rev = rev;
        final o = LiveOverlay.from(st);
        _lastEditor = '${st['updatedByName'] ?? ''}';
        if (!o.same(_shown)) {
          // Changed on another phone or the web admin (Live control).
          for (final c in [_name, _topic, _tag]) {
            c.removeListener(_overlayChanged);
          }
          _name.text = o.name;
          _topic.text = o.topic;
          _tag.text = o.tag;
          for (final c in [_name, _topic, _tag]) {
            c.addListener(_overlayChanged);
          }
          setState(() {
            _lang = o.lang;
            _showLower = o.showLower;
            _showLogo = o.showLogo;
            _showTag = o.showTag;
          });
          await _draw(o);
        }
        if ('${st['title'] ?? ''}'.isNotEmpty && st['title'] != _title.text) _title.text = '${st['title']}';
      } catch (_) {}
    });
  }

  /// A change made on this phone: show it, and share it with Live control while live.
  Future<void> _localChange() async {
    final o = _overlay;
    await _draw(o);
    if (_phase == _Phase.onAir && _serverOk) {
      final st = await _svc.patchState({...o.toJson(), 'title': _title.text.trim()}).catchError((Object _) => null);
      if (st != null) _rev = (st['rev'] as num?)?.toInt() ?? _rev;
    }
  }

  Future<void> _end() async {
    final ok = _offline
        ? await confirm(context, title: 'Stop recording?', message: 'The recording is kept on this phone and put in the Gallery.', action: 'Stop', danger: true)
        : await confirm(context, title: 'End the live for everyone?', message: 'Viewers will see that the live has ended. Your recording is kept on the phone.', action: 'End live', danger: true);
    if (!ok) return;
    await _finish();
  }

  /// Ends the live. [remote]: another admin ended it (web admin or another phone).
  Future<void> _finish({bool remote = false}) async {
    if (_phase != _Phase.onAir) return;
    setState(() => _phase = _Phase.ending);
    _poll?.cancel();
    _aud?.stop();
    _retryTimer?.cancel();
    _stage.stopLoop();
    // The outro plays to viewers and into the recording, then the live stops on it.
    if (_st.outro && !remote) {
      try {
        await _stage.outro(sound: _st.outroSound);
      } catch (_) {}
    }
    _clock?.cancel();
    _recTicker?.cancel();
    final r = await _engine.stop();
    Recordings.active = null;
    unawaited(_stage.clearTitles());
    if (!remote && !_offline) _svc.status('ended', title: _title.text.trim(), test: _test).catchError((Object _) => false);
    await _engine.foreground(false);
    await _engine.keepScreenOn(false);
    await _engine.close();
    await _engine.orientation('free');
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    final length = _startedAt == null ? Duration.zero : DateTime.now().difference(_startedAt!);
    if (!mounted) return;
    setState(() {
      _phase = _Phase.ended;
      _texture = null;
      _path = r.path;
      _bytes = r.bytes;
      _length = length;
      _quality = 'small';
    });
    unawaited(_backup());
  }

  /// Straight after the live, with no question: the recording is copied to the Gallery, and the
  /// app keeps its own copy too (Recordings). Nothing is ever deleted by the app.
  Future<void> _backup() async {
    final rec = _rec ?? (_path == null ? null : await Recordings.of(_path!));
    if (rec == null || !rec.local.existsSync()) return;
    _rec = rec;
    await rec.update({'title': _title.text.trim(), 'lang': _lang, 'lengthMs': _length.inMilliseconds, 'height': _recordHeight, 'portrait': _portrait});
    if (mounted) setState(() => _galleryNote = 'Putting it in the Gallery…');
    try {
      final where = await Recordings.toGallery(rec);
      if (mounted) setState(() => _galleryNote = 'Saved in $where');
    } catch (e) {
      if (mounted) setState(() => _galleryNote = 'Kept in the app\'s folder, listed in Recordings (the Gallery did not take it: ${plainError(e)})');
    }
  }

  // ---- after the live -----------------------------------------------------------------

  Future<void> _saveToWebsite() async {
    final rec = _rec ?? (_path == null ? null : await Recordings.of(_path!));
    if (rec == null) {
      if (mounted) toast(context, 'The recording is no longer on this phone.');
      return;
    }
    final q = _quality == 'original' ? originalQuality : videoQualities.firstWhere((x) => x.id == _quality);
    if (!mounted) return;
    await uploadRecording(context, rec, q);
    if (mounted) setState(() => _opened = true);
  }

  /// Back to the camera for another live. The recording is already kept (Recordings and the Gallery).
  Future<void> _again() async {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const LiveScreen()));
  }

  // ---- sheets -------------------------------------------------------------------------

  Future<void> _editTitle() async {
    final c = TextEditingController(text: _title.text);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Title of the live'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'For example: Tafsir Surah Al-Kahf · Session 13'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (v == null) return;
    setState(() => _title.text = v);
    if (_phase == _Phase.onAir) _localChange();
  }

  /// Studio: the lower third (speaker, topic, language), the logo, and the live's options.
  Future<void> _studio() async {
    final s = _s;
    if (s == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Brand.sand,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (c, set) {
            void both(VoidCallback f) {
              setState(f);
              set(() {});
            }

            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.86),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    FormSection(
                      title: 'Lower third',
                      note: 'The speaker\'s name and the topic at the bottom of the picture.',
                      children: [
                        if (s.speakers.isNotEmpty) ...[
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final sp in s.speakers)
                                ChoiceChip(
                                  label: Text(
                                    sp.name,
                                    style: TextStyle(fontSize: 12.5, color: Brand.brownDark, fontWeight: _name.text == sp.name ? FontWeight.w700 : FontWeight.w500),
                                  ),
                                  selected: _name.text == sp.name,
                                  selectedColor: const Color(0xFFFDF3E4),
                                  labelStyle: TextStyle(fontSize: 12.5, color: Brand.brownDark, fontWeight: _name.text == sp.name ? FontWeight.w700 : FontWeight.w500),
                                  checkmarkColor: Brand.brownDark,
                                  onSelected: (_) => both(() => _useSpeaker(sp)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                        _input(_name, 'Speaker\'s name', rtl: _lang == 'ar'),
                        const SizedBox(height: 8),
                        _input(_topic, 'Topic (optional)', rtl: _lang == 'ar'),
                        const SizedBox(height: 10),
                        Segmented(
                          options: _langs,
                          value: _lang,
                          onChanged: (v) {
                            both(() => _lang = v);
                            _overlayChanged(now: true);
                          },
                        ),
                        _switch('Show the lower third', _showLower, (v) {
                          both(() => _showLower = v);
                          _localChange();
                        }),
                        if (_phase == _Phase.onAir && _serverOk)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(onPressed: _localChange, child: const Text('Share these words with Live control')),
                          ),
                      ],
                    ),
                    FormSection(
                      title: 'Programme tag',
                      note: 'A small label at the top left, such as "Karatun Mako".',
                      children: [
                        _input(_tag, 'Programme name', rtl: _lang == 'ar'),
                        _switch('Show the tag', _showTag, (v) {
                          both(() => _showTag = v);
                          _localChange();
                        }),
                      ],
                    ),
                    FormSection(
                      title: 'Imprint',
                      note: 'The foundation\'s frame, landscape or portrait to match the live.',
                      children: [
                        _switch('Show the foundation imprint', _showLogo, (v) {
                          both(() => _showLogo = v);
                          _localChange();
                        }),
                        const SizedBox(height: 4),
                        const Text('Animate it every', style: TextStyle(fontSize: 13, color: Brand.muted)),
                        const SizedBox(height: 6),
                        Segmented(
                          options: const [('0', 'Never', null), ('5', '5 min', null), ('10', '10 min', null), ('15', '15 min', null)],
                          value: '${_st.imprintEvery}',
                          onChanged: (v) {
                            both(() => _st.imprintEvery = int.parse(v));
                            _st.save();
                            if (_phase == _Phase.onAir) _stage.startLoop(_st.imprintEvery);
                          },
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(onPressed: _showLogo ? _stage.playImprintLoop : null, child: const Text('Play the animation now')),
                        ),
                      ],
                    ),
                    FormSection(
                      title: 'Pictures and GIFs',
                      note: 'On the screen: drag a picture to move it, pinch to resize it (its shape stays the same). Lock it once it is in place.',
                      children: [
                        for (final m in _media) _mediaRow(m, both),
                        if (_media.length < LiveMediaStore.maxPictures) GoldButton('Add a picture or GIF', icon: Icons.add_photo_alternate_outlined, outline: true, onTap: () => _addMedia(both)),
                      ],
                    ),
                    FormSection(
                      title: 'Intro and outro',
                      note: 'About six seconds of the foundation\'s logo drawing itself, at the start and at the end, with their own sounds. They are in the live and in the recording.',
                      children: [
                        _switch('Play the intro when starting', _st.intro, (v) {
                          both(() => _st.intro = v);
                          _st.save();
                        }),
                        if (_st.intro)
                          _switch('Sound with the intro', _st.introSound, (v) {
                            both(() => _st.introSound = v);
                            _st.save();
                          }),
                        _switch('Play the outro when ending', _st.outro, (v) {
                          both(() => _st.outro = v);
                          _st.save();
                        }),
                        if (_st.outro)
                          _switch('Sound with the outro', _st.outroSound, (v) {
                            both(() => _st.outroSound = v);
                            _st.save();
                          }),
                        if (_phase == _Phase.ready)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () {
                                Navigator.pop(c);
                                _stage.intro(sound: _st.introSound);
                              },
                              child: const Text('Preview the intro'),
                            ),
                          ),
                      ],
                    ),
                    if (_phase == _Phase.ready)
                      FormSection(
                        title: 'Picture sent to Facebook',
                        note: '720p suits most connections. 1080p is sharper but needs a strong connection (about 5 Mbps up). The copy on this phone is always 1080p. It cannot change once live.',
                        children: [
                          Segmented(
                            options: const [('720', '720p', null), ('1080', '1080p', null)],
                            value: _st.fullHd ? '1080' : '720',
                            onChanged: (v) async {
                              both(() => _st.fullHd = v == '1080');
                              await _st.save();
                              await _openCamera();
                            },
                          ),
                        ],
                      ),
                    if (_phase == _Phase.ready)
                      FormSection(
                        title: 'This live',
                        children: [
                          if (!_test) ...[
                            _switch('Show the live in our app', _showOnSite, (v) => both(() => _showOnSite = v)),
                            _switch('Notify app users when we go live', _notify, (v) => both(() => _notify = v)),
                          ] else
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: Text('Private test: nothing shows in our app and nobody is notified.', style: TextStyle(color: Brand.muted, fontSize: 13)),
                            ),
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Text('Every live is recorded on this phone and put in the Gallery when it ends.', style: TextStyle(color: Brand.muted, fontSize: 12.5)),
                          ),
                        ],
                      ),
                    if (_phase == _Phase.onAir && _serverOk && !s.pageMode)
                      FormSection(
                        title: 'Facebook link (optional)',
                        note: 'Paste the live\'s Facebook link so people can watch it inside our app.',
                        children: [
                          _input(_videoUrl, 'https://www.facebook.com/…/videos/…'),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () async {
                                final ok = await _svc
                                    .status('live', title: _title.text.trim(), showOnSite: _showOnSite, notify: false, portrait: _portrait, videoUrl: _videoUrl.text.trim(), test: _test)
                                    .catchError((Object _) => false);
                                if (c.mounted) toast(c, ok ? 'Link saved. The app can play the live now.' : 'The link could not be saved.');
                              },
                              child: const Text('Save link'),
                            ),
                          ),
                        ],
                      ),
                    GoldButton('Done', onTap: () => Navigator.pop(c)),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    _localChange();
  }

  // ---- pictures and GIFs ----------------------------------------------------------------

  Future<void> _saveMedia() async {
    await LiveMediaStore.save(_media);
    await _stage.setMedia(_media);
  }

  Future<void> _addMedia(void Function(VoidCallback) both) async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      if (files.isEmpty || files.first.path == null) return;
      final m = await LiveMediaStore.add(files.first.path!, files.first.name);
      both(() => _media.add(m));
      await _saveMedia();
      if (mounted && m.fit == 'free') toast(context, 'Added at the top right. Drag it on the screen to move it, pinch to resize it.');
    } catch (e) {
      if (mounted) toast(context, 'That picture could not be added: ${plainError(e)}');
    }
  }

  Widget _mediaRow(LiveMedia m, void Function(VoidCallback) both) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(16)),
    child: Column(
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 52,
                height: 40,
                color: const Color(0xFF2A2018),
                child: Image.file(File(m.path), fit: BoxFit.contain),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                m.name.isEmpty ? (m.gif ? 'GIF' : 'Picture') : m.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
              ),
            ),
            IconButton(
              tooltip: m.locked ? 'Unlock' : 'Lock in place',
              onPressed: () {
                both(() => m.locked = !m.locked);
                LiveMediaStore.save(_media);
              },
              icon: Icon(m.locked ? Icons.lock_rounded : Icons.lock_open_rounded, color: m.locked ? Brand.gold : Brand.muted),
            ),
            Switch(
              value: m.show,
              activeThumbColor: Brand.gold,
              onChanged: (v) {
                both(() => m.show = v);
                _saveMedia();
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Segmented(
                options: const [('free', 'Free', null), ('full', 'Full screen', null), ('inside', 'Fit inside', null)],
                value: m.fit,
                enabled: !m.locked,
                onChanged: (v) {
                  both(() => m.fit = v);
                  _saveMedia();
                },
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              onPressed: m.locked
                  ? null
                  : () async {
                      both(() => _media.remove(m));
                      await _saveMedia();
                      await LiveMediaStore.remove(m);
                    },
              icon: const Icon(Icons.delete_outline_rounded, color: Brand.muted),
            ),
          ],
        ),
      ],
    ),
  );

  /// Touching the picture: picks the top unlocked picture under the finger (free placement only).
  LiveMedia? _mediaAt(Offset local, Size size) {
    final fw = _portrait ? liveHeight : liveWidth, fh = _portrait ? liveWidth : liveHeight;
    final px = local.dx / size.width * 100, py = local.dy / size.height * 100;
    for (final m in _media.reversed) {
      if (!m.show || m.locked || m.fit != 'free') continue;
      final b = m.box(_portrait, fw, fh);
      if (px >= b.x && px <= b.x + b.w && py >= b.y && py <= b.y + b.h) return m;
    }
    return null;
  }

  MediaPlace _placeOf(LiveMedia m) {
    final fw = _portrait ? liveHeight : liveWidth, fh = _portrait ? liveWidth : liveHeight;
    final b = m.box(_portrait, fw, fh);
    return MediaPlace(b.x, b.y, b.w);
  }

  void _setPlace(LiveMedia m, MediaPlace p) {
    if (_portrait) {
      m.port = p;
    } else {
      m.land = p;
    }
  }

  /// Over the picture: drag and pinch the pictures, and a frame around the one being moved.
  Widget _mediaGestures() => LayoutBuilder(
    builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      final m = _picked;
      Widget? frame;
      if (m != null) {
        final fw = _portrait ? liveHeight : liveWidth, fh = _portrait ? liveWidth : liveHeight;
        final b = m.box(_portrait, fw, fh);
        frame = Positioned(
          left: b.x / 100 * size.width,
          top: b.y / 100 * size.height,
          width: b.w / 100 * size.width,
          height: b.h / 100 * size.height,
          child: IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: Brand.gold, width: 2),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        );
      }
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onScaleStart: (d) {
                final hit = _mediaAt(d.localFocalPoint, size);
                _pickTimer?.cancel();
                setState(() {
                  _picked = hit;
                  _pickStart = hit == null ? null : _placeOf(hit);
                });
              },
              onScaleUpdate: (d) {
                final m = _picked, start = _pickStart;
                if (m == null || start == null) return;
                // One finger moves it; two fingers also resize it around its middle (its shape stays the same).
                final fw = _portrait ? liveHeight : liveWidth, fh = _portrait ? liveWidth : liveHeight;
                final aspect = m.ih / m.iw * fw / fh;
                final cur = _placeOf(m);
                final w = d.pointerCount > 1 ? (start.w * d.scale).clamp(3.0, 200.0) : cur.w;
                final cx = cur.x + cur.w / 2 + d.focalPointDelta.dx / size.width * 100;
                final cy = cur.y + cur.w * aspect / 2 + d.focalPointDelta.dy / size.height * 100;
                final next = MediaPlace(cx - w / 2, cy - w * aspect / 2, w);
                setState(() => _setPlace(m, next));
                _stage.place(m);
              },
              onScaleEnd: (_) {
                if (_picked == null) return;
                LiveMediaStore.save(_media);
                _pickTimer = Timer(const Duration(milliseconds: 1200), () {
                  if (mounted) setState(() => _picked = null);
                });
              },
            ),
          ),
          ?frame,
          if (m != null)
            Positioned(
              left: 8,
              top: 8,
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    m.locked = true;
                    _picked = null;
                  });
                  LiveMediaStore.save(_media);
                  toast(context, 'Locked. Unlock it in Studio to move it again.');
                },
                child: _glass(
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_rounded, color: Colors.white, size: 15),
                      SizedBox(width: 5),
                      Text(
                        'Lock in place',
                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  // ---- build --------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase != _Phase.onAir && _phase != _Phase.ending,
      onPopInvokedWithResult: (did, _) {
        if (!did && _phase == _Phase.onAir) _end();
      },
      child: switch (_phase) {
        _Phase.loading => const Scaffold(
          backgroundColor: Colors.black,
          body: Center(child: CircularProgressIndicator(color: Brand.gold)),
        ),
        _Phase.ready || _Phase.onAir || _Phase.ending => _stageView(),
        _Phase.ended => _ended(),
      },
    );
  }

  /// The camera screen, before and during the live. The picture keeps the live's shape (16:9 or 9:16);
  /// the controls sit in the space the picture leaves free, so they cover as little of it as possible.
  Widget _stageView() {
    final onAir = _phase == _Phase.onAir || _phase == _Phase.ending;
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: OrientationBuilder(
        builder: (context, o) {
          _orientationChanged(o);
          final land = o == Orientation.landscape;
          return LayoutBuilder(
            builder: (context, box) {
              final pad = MediaQuery.paddingOf(context);
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (_texture != null)
                    Center(
                      child: AspectRatio(
                        aspectRatio: _portrait ? 9 / 16 : 16 / 9,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Texture(textureId: _texture!),
                            if (_media.any((m) => m.show && !m.locked && m.fit == 'free')) _mediaGestures() else _zoomGestures(),
                            Positioned(left: 0, right: 0, bottom: 12, child: Center(child: _zoomChip())),
                          ],
                        ),
                      ),
                    )
                  else
                    const Center(child: CircularProgressIndicator(color: Brand.gold)),
                  if (land) ..._landscape(box, pad, onAir) else ..._portraitLayout(box, pad, onAir),
                  if (_error != null || _needsPermission) Center(child: _problem()),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Landscape: a column of controls on each side of the picture. Go live (then End) sits in the middle of the right side.
  List<Widget> _landscape(BoxConstraints box, EdgeInsets pad, bool onAir) {
    final picW = box.maxHeight * 16 / 9;
    final side = ((box.maxWidth - picW) / 2).clamp(0.0, double.infinity);
    final leftW = (side > pad.left + 72 ? side : pad.left + 76).toDouble();
    final rightW = (side > pad.right + 72 ? side : pad.right + 76).toDouble();
    final overPicture = side < 72;
    Widget col({required double width, required EdgeInsets inset, required List<Widget> children}) => Container(
      width: width,
      padding: inset,
      decoration: overPicture ? const BoxDecoration(color: Color(0x73000000)) : null,
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: children),
    );
    final s = _s;
    return [
      Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        child: col(
          width: leftW,
          inset: EdgeInsets.fromLTRB(pad.left, 12, 0, 12),
          children: [
            if (onAir) _statsColumn() else _circle(Icons.close_rounded, () => Navigator.maybePop(context), tip: 'Close', color: _soft, size: 42),
            Column(mainAxisSize: MainAxisSize.min, children: [_flipTool(), const SizedBox(height: 12), _micTool()]),
            if (!onAir && s != null && s.canManage)
              _circle(Icons.settings_outlined, _openSettings, tip: 'Live settings', color: _soft, size: 42)
            else if (onAir && _audOn)
              _commentsTool()
            else
              const SizedBox(height: 42),
          ],
        ),
      ),
      Positioned(
        right: 0,
        top: 0,
        bottom: 0,
        child: col(
          width: rightW,
          inset: EdgeInsets.fromLTRB(0, 12, pad.right, 12),
          children: [
            _tool(Icons.layers_outlined, 'Studio', _studio),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onAir) ...[_liveBadge(small: true), const SizedBox(height: 8)] else ...[_modeSwitch(vertical: true), const SizedBox(height: 10)],
                _bigButton(onAir),
              ],
            ),
            _lowerTool(),
          ],
        ),
      ),
      // Inside the picture, all at the top: the state, the title and any problem, so the lower third stays visible.
      Positioned(
        left: leftW + 8,
        right: rightW + 8,
        top: 10,
        child: Column(mainAxisSize: MainAxisSize.min, children: [onAir ? _audienceLine() : _readyChip(), const SizedBox(height: 8), _titlePill(onAir), const SizedBox(height: 8), ..._banners()]),
      ),
      if (onAir && _audOn)
        // Left of the picture, between the tag at the top and the lower third at the bottom.
        Positioned(
          left: leftW + 8,
          top: box.maxHeight * 0.2,
          height: box.maxHeight * 0.52,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: CommentStack(feed: _aud!, width: 205, onOpen: () => showCommentsSheet(context, _aud!)),
          ),
        ),
    ];
  }

  /// Portrait: the state at the top, one row of buttons at the bottom with Go live (then End) in the centre.
  List<Widget> _portraitLayout(BoxConstraints box, EdgeInsets pad, bool onAir) {
    final s = _s;
    return [
      const Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: 300,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xB3000000), Color(0x00000000)]),
          ),
        ),
      ),
      const Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: 120,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x80000000), Color(0x00000000)]),
          ),
        ),
      ),
      Positioned(
        left: 14,
        right: 14,
        top: pad.top + 10,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onAir)
              Row(
                children: [
                  Expanded(
                    child: Align(alignment: Alignment.centerLeft, child: _statsRow()),
                  ),
                  if (_audOn) ...[ViewerCount(feed: _aud!), const SizedBox(width: 6)],
                  _liveBadge(),
                ],
              )
            else
              Row(
                children: [
                  _circle(Icons.close_rounded, () => Navigator.maybePop(context), tip: 'Close', size: 42),
                  Expanded(child: Center(child: _readyChip())),
                  if (s != null && s.canManage) _circle(Icons.settings_outlined, _openSettings, tip: 'Live settings', size: 42) else const SizedBox(width: 42),
                ],
              ),
            if (onAir) ...[const SizedBox(height: 8), _audienceLine()],
            // The title, the mode switch and any problem sit up here, so the lower third at the bottom stays visible.
            const SizedBox(height: 10),
            ..._banners(),
            _titlePill(onAir),
            if (!onAir) ...[const SizedBox(height: 10), _modeSwitch()],
          ],
        ),
      ),
      if (onAir && _audOn)
        Positioned(
          left: 12,
          bottom: pad.bottom + 120,
          child: CommentStack(feed: _aud!, width: box.maxWidth * 0.66, hideButton: true, onOpen: () => showCommentsSheet(context, _aud!)),
        ),
      Positioned(
        left: 12,
        right: 12,
        bottom: pad.bottom + 14,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [_flipTool(), _micTool(), _bigButton(onAir), _tool(Icons.layers_outlined, 'Studio', _studio), _lowerTool()],
            ),
          ],
        ),
      ),
    ];
  }

  static const _soft = Color(0x26FFFFFF);

  bool _audShown = false;
  void _audChanged() {
    final on = _aud != null && (_aud!.available || _aud!.comments.isNotEmpty);
    if (on != _audShown && mounted) setState(() => _audShown = on);
  }

  bool get _audOn => _audShown && _aud != null && (_phase == _Phase.onAir || _phase == _Phase.ending);

  Widget _commentsTool() => ListenableBuilder(
    listenable: _aud!,
    builder: (context, _) {
      final a = _aud!;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          _tool(a.hidden ? Icons.speaker_notes_off_outlined : Icons.chat_bubble_outline_rounded, 'Comments', () => a.setHidden(!a.hidden), on: !a.hidden),
          if (a.hidden && a.unseen > 0)
            Positioned(
              right: -2,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  a.unseen > 99 ? '99+' : '${a.unseen}',
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                ),
              ),
            ),
        ],
      );
    },
  );

  Future<void> _openSettings() async {
    final s = _s;
    if (s == null) return;
    await pushFull(context, LiveSettingsScreen(service: _svc, settings: s));
    if (mounted) setState(() {});
    _overlayChanged(now: true);
  }

  Widget _tool(IconData icon, String label, VoidCallback? onTap, {bool on = false, Color? color}) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _circle(icon, onTap, tip: label, color: color ?? (on ? Brand.gold : _scrim), size: 44),
      const SizedBox(height: 4),
      Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700, shadows: [Shadow(blurRadius: 4)]),
      ),
    ],
  );

  Widget _flipTool() => _tool(
    Icons.flip_camera_android_rounded,
    'Flip',
    _texture == null
        ? null
        : () async {
            await _engine.flip();
            // The other camera has its own zoom range: start again at 1x.
            final z = await _engine.zoom(1);
            if (!mounted) return;
            setState(() {
              _zoom = z.zoom;
              _zoomMin = z.min;
              _zoomMax = z.max;
            });
          },
  );

  Future<void> _zoomRange() async {
    final z = await _engine.zoom();
    if (!mounted) return;
    setState(() {
      _zoom = z.zoom;
      _zoomMin = z.min;
      _zoomMax = z.max;
    });
  }

  void _setZoom(double level, {bool force = false}) {
    final l = level.clamp(_zoomMin, _zoomMax <= _zoomMin ? _zoomMin : _zoomMax).toDouble();
    setState(() {
      _zoom = l;
      _zoomShownUntil = DateTime.now().add(const Duration(seconds: 2));
    });
    final now = DateTime.now();
    if (!force && now.difference(_zoomSent) < const Duration(milliseconds: 40)) return;
    _zoomSent = now;
    unawaited(_engine.zoom(l));
  }

  /// Pinch on the picture to zoom; the level shows for a moment, tap it to go back to 1x.
  Widget _zoomGestures() => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onScaleStart: (_) {
      _zoomStart = _zoom;
      if (_zoomMax <= 1) unawaited(_zoomRange());
    },
    onScaleUpdate: (d) {
      if (d.pointerCount < 2 || _zoomMax <= _zoomMin) return;
      _setZoom(_zoomStart * d.scale);
    },
    onScaleEnd: (_) => _setZoom(_zoom, force: true),
  );

  Widget _zoomChip() {
    final show = DateTime.now().isBefore(_zoomShownUntil) || _zoom > 1.05;
    if (!show) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () => _setZoom(1, force: true),
      child: _glass(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          '${_zoom.toStringAsFixed(1)}×',
          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _micTool() => _tool(_muted ? Icons.mic_off_rounded : Icons.mic_none_rounded, _muted ? 'Mic off' : 'Mic', () {
    setState(() => _muted = !_muted);
    _engine.mute(_muted);
  }, color: _muted ? _red : null);

  Widget _lowerTool() => _tool(Icons.subtitles_outlined, 'Lower third', () {
    setState(() => _showLower = !_showLower);
    _localChange();
  }, on: _showLower);

  /// The one big button: Go live (red, or amber for a private test) before; End (a stop square) during the live.
  Widget _bigButton(bool onAir) {
    final s = _s;
    final ready = _offline || (s?.ready ?? false);
    final canStart = ready && !_starting && _texture != null && _error == null;
    final label = onAir
        ? (_phase == _Phase.ending ? (_st.outro ? 'Outro…' : 'Ending…') : (_offline ? 'Stop' : 'End'))
        : (_offline ? 'Record' : (!ready ? 'No stream key' : (_test ? 'Start test' : 'Go live')));
    final Widget inner = onAir
        ? Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(6)),
          )
        : Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: (_test && !_offline ? _amber : _red).withValues(alpha: canStart ? 1 : 0.45),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: _starting ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white)) : null,
          );
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onAir
            ? (_phase == _Phase.onAir ? _end : null)
            : (canStart ? _goLive : (!ready && s != null ? () => toast(context, s.canManage ? 'Add the stream key in Live settings first.' : 'A Super Admin must add the stream key first.') : null)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.92), width: 3),
              ),
              alignment: Alignment.center,
              child: inner,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 4)]),
            ),
          ],
        ),
      ),
    );
  }

  /// Public, private test or offline recording, chosen before starting. Fixed once started.
  /// With no internet, or for admins who may not go live, only Offline can be chosen.
  Widget _modeSwitch({bool vertical = false}) {
    final onlyOffline = (_s?.offline ?? false) || !(_s?.canGoLive ?? true);
    Widget seg(String label, IconData? icon, String mode) {
      final on = mode == (_offline ? 'offline' : (_test ? 'test' : 'public'));
      final enabled = mode == 'offline' || !onlyOffline;
      final color = mode == 'test' ? _amber : (mode == 'offline' ? Brand.gold : Colors.white);
      final fg = on ? (mode == 'public' ? Brand.brownDark : Colors.white) : (enabled ? Colors.white70 : Colors.white30);
      return GestureDetector(
        onTap: !enabled
            ? () => toast(context, (_s?.offline ?? false) ? 'There is no internet: only an offline recording is possible.' : 'Only Super Admins, and the admins they allow, can go live.')
            : () async {
                setState(() {
                  _offline = mode == 'offline';
                  if (!_offline) _test = mode == 'test';
                });
                final p = await SharedPreferences.getInstance();
                await p.setBool('live_offline', _offline);
                if (!_offline) await p.setBool('live_test', _test);
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: vertical ? const EdgeInsets.symmetric(horizontal: 8, vertical: 5) : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: on ? color : Colors.transparent, borderRadius: BorderRadius.circular(30)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 15, color: fg), const SizedBox(width: 5)],
              Text(
                label,
                style: TextStyle(fontSize: vertical ? 10.5 : 12.5, fontWeight: FontWeight.w800, color: fg),
              ),
            ],
          ),
        ),
      );
    }

    if (vertical) {
      return _glass(
        padding: const EdgeInsets.all(3),
        child: Column(mainAxisSize: MainAxisSize.min, children: [seg('TEST', null, 'test'), seg('PUBLIC', null, 'public'), seg('OFFLINE', null, 'offline')]),
      );
    }
    return _glass(
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [seg('Public', Icons.public_rounded, 'public'), seg('Test', Icons.lock_outline_rounded, 'test'), seg('Offline', Icons.cloud_off_rounded, 'offline')],
      ),
    );
  }

  String _platformNames() {
    final names = {for (final (id, label) in livePlatforms) id: label};
    final list = [for (final id in _chosen) names[id]!];
    return list.length <= 2 ? list.join(' + ') : '${list.first} + ${list.length - 1} more';
  }

  /// During a live on several platforms: each one's state (relay: whether the relay receives it).
  String _targetLine() {
    if (_svc.relayOutputs.isNotEmpty || (_targets.length == 1 && _targets.first.id == 'relay')) {
      final st = _tStates['relay'] ?? (_conn == 'live' ? 'connected' : 'connecting');
      return '${st == 'connected' ? 'Relay receiving' : 'Relay connecting…'} → ${_svc.relayOutputs.join(', ')}';
    }
    String mark(String st) => switch (st) {
      'connected' => '✓',
      'failed' || 'auth' => '✕',
      'stopped' => '–',
      _ => '…',
    };
    return [for (final t in _targets) '${t.label} ${mark(_tStates[t.id] ?? 'connecting')}'].join('  ');
  }

  /// Before the live: choose the platforms for this one, and paste Instagram's (or TikTok's) key.
  Future<void> _choosePlatforms() async {
    final s = _s;
    if (s == null) return;
    final pick = {..._platforms};
    final ig = TextEditingController(text: _once['instagram']?.key ?? '');
    final igServer = TextEditingController(text: _once['instagram']?.server ?? '');
    final tk = TextEditingController(text: _once['tiktok']?.key ?? '');
    final tkServer = TextEditingController(text: _once['tiktok']?.server ?? '');
    final tiktokNeedsKey = s.destinations['tiktok']?['ready'] != true && !s.connected('tiktok');
    final igNeedsKey = !s.connected('instagram');
    final ok = await showAdminSheet<bool>(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Where this live goes',
                style: TextStyle(fontFamily: 'Agency', fontSize: 26, color: Brand.brownDark),
              ),
              Text(
                s.path == 'relay' ? 'Relay: the phone sends one stream; the relay passes it on.' : 'Direct: the phone sends to each one (more upload needed).',
                style: const TextStyle(fontSize: 12.5, color: Brand.muted),
              ),
              const SizedBox(height: 10),
              for (final (id, label) in livePlatforms)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: Brand.gold,
                  value: pick.contains(id),
                  title: Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
                  ),
                  subtitle: Text(switch (id) {
                    'facebook' => s.ready ? 'Ready' : 'No stream key',
                    'youtube' => s.youtubeConnected ? 'Ready (connected)' : (s.destinations['youtube']?['ready'] == true ? 'Ready' : 'Add the key in Live settings first'),
                    'instagram' => igNeedsKey ? 'Paste this live\'s key below' : 'Ready (connected)',
                    _ => tiktokNeedsKey ? 'Paste this live\'s key below' : (s.connected('tiktok') ? 'Ready (connected)' : 'Ready'),
                  }, style: const TextStyle(fontSize: 12, color: Brand.muted)),
                  onChanged: (v) => set(() => v == true ? pick.add(id) : pick.remove(id)),
                ),
              if (pick.contains('instagram') && igNeedsKey) ...[
                const SizedBox(height: 4),
                const Text('Instagram: on a computer, open instagram.com, choose Create, then Live video, and copy the stream key.', style: TextStyle(fontSize: 12, color: Brand.brown)),
                TextField(
                  controller: igServer,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Instagram stream URL (starts with rtmps://)'),
                ),
                TextField(
                  controller: ig,
                  autocorrect: false,
                  enableSuggestions: false,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Instagram stream key'),
                ),
              ],
              if (pick.contains('tiktok') && tiktokNeedsKey) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: tkServer,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'TikTok server URL'),
                ),
                TextField(
                  controller: tk,
                  autocorrect: false,
                  enableSuggestions: false,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'TikTok stream key'),
                ),
              ],
              if (pick.length > 3 && s.path != 'relay')
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Four at once directly needs strong upload (about 13 Mbps at 720p). The relay needs only one.', style: TextStyle(fontSize: 12, color: Color(0xFFB54A2A))),
                ),
              const SizedBox(height: 12),
              GoldButton('Done', icon: Icons.check_rounded, onTap: pick.isEmpty ? null : () => Navigator.pop(c, true)),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _platforms = pick;
      _once.remove('instagram');
      _once.remove('tiktok');
      if (pick.contains('instagram') && igNeedsKey && ig.text.trim().isNotEmpty) _once['instagram'] = LiveTarget.typed('instagram', 'Instagram', igServer.text, ig.text);
      if (pick.contains('tiktok') && tiktokNeedsKey && tk.text.trim().isNotEmpty) _once['tiktok'] = LiveTarget.typed('tiktok', 'TikTok', tkServer.text, tk.text);
    });
  }

  /// Before the live: is Facebook ready, the picture size and the space left.
  Widget _readyChip() {
    final ready = _offline || (_s?.ready ?? false);
    final text = [
      if (_offline) 'Offline recording' else if (!ready) 'Facebook · no stream key' else if (_test) 'Facebook Page · ready' else '${_platformNames()} · ready',
      '${_portrait ? 'Portrait' : 'Landscape'} ${liveHeight}p',
      if (_record) 'copy ${_recordHeight}p',
      if (_free >= 0) '${fmtSize(_free)} free',
    ].join(' · ');
    return GestureDetector(
      onTap: _offline || _test || _phase != _Phase.ready ? null : _choosePlatforms,
      child: _glass(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: ready ? const Color(0xFF5BD08A) : _red, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// During the live: who can see it. For a private test, tapping it opens the Test check.
  Widget _audienceLine() => GestureDetector(
    onTap: _test ? _testCheck : null,
    child: _glass(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_offline ? Icons.cloud_off_rounded : (_test ? Icons.lock_outline_rounded : Icons.public_rounded), color: Colors.white, size: 13),
          const SizedBox(width: 5),
          Text(
            _offline
                ? 'Offline recording · on this phone only'
                : _test
                ? 'Private test · ${switch (_fbReceiving) {
                    true => 'Facebook receiving',
                    false => 'not reaching Facebook yet',
                    null => 'hidden from everyone',
                  }}'
                : (_targets.length > 1 || _svc.relayOutputs.isNotEmpty ? 'Public · ${_targetLine()}' : 'Public · everyone can see it'),
            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          if (_test) ...[const SizedBox(width: 4), const Icon(Icons.info_outline_rounded, color: Colors.white70, size: 13)],
        ],
      ),
    ),
  );

  /// LIVE (red) or TEST (amber) with the time on air.
  Widget _liveBadge({bool small = false}) {
    final live = _conn == 'live' || _conn == 'recording';
    final label = switch (_conn) {
      'live' || 'recording' => fmtClock(_elapsed),
      'retrying' => 'Reconnecting…',
      'failed' => 'Stopped',
      _ => 'Connecting…',
    };
    final color = live ? (_test ? _amber : _red) : const Color(0xCC6B5B48);
    const style = TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFeatures: [FontFeature.tabularFigures()]);
    if (small) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
            child: Text(_offline || _streamOff ? 'REC' : (_test ? 'TEST' : 'LIVE'), style: style.copyWith(fontSize: 11)),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: style.copyWith(fontSize: live ? 13 : 10.5),
          ),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
      child: Text(live ? '${_offline || _streamOff ? 'REC' : (_test ? 'TEST' : 'LIVE')}  $label' : label, style: style.copyWith(fontSize: 13)),
    );
  }

  bool get _uploadGood => _throughput.isEmpty || _throughput == 'unknown' || _throughput == 'good' || _throughput == 'excellent';
  String get _mbps => _bps > 0 ? (_bps / 1000000).toStringAsFixed(1) : '…';

  void _statusDetails() {
    if (_test) return _testCheck();
    setState(() => _statusOpen = !_statusOpen);
  }

  String get _detailText => [
    _uploadGood ? 'Upload good' : 'Upload weak: the picture is lowered by itself',
    if (_free >= 0) '${fmtSize((_free - _recordBytes).clamp(0, _free))} left on phone',
    if (_lastEditor.isNotEmpty) 'Last change: $_lastEditor',
  ].join('\n');

  /// Landscape: upload speed and recording size, one under the other.
  Widget _statsColumn() {
    const t = TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1.2);
    return GestureDetector(
      onTap: _statusDetails,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_offline) ...[
            Icon(Icons.network_check_rounded, size: 18, color: _uploadGood ? const Color(0xFF5BD08A) : const Color(0xFFFFC44D)),
            Text('$_mbps\nMbps', textAlign: TextAlign.center, style: t),
          ],
          if (_path != null) ...[const SizedBox(height: 8), const Icon(Icons.fiber_manual_record, size: 12, color: _red), Text(fmtSize(_recordBytes), textAlign: TextAlign.center, style: t)],
          if (_audOn) ...[const SizedBox(height: 8), ViewerCount(feed: _aud!, pill: false, column: true)],
          if (_statusOpen && !_test) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: 70,
              child: Text(
                _detailText,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 9.5),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Portrait: upload speed and recording size in one line; tap for details.
  Widget _statsRow() => GestureDetector(
    onTap: _statusDetails,
    child: _glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_offline) ...[
                Icon(Icons.network_check_rounded, size: 15, color: _uploadGood ? const Color(0xFF5BD08A) : const Color(0xFFFFC44D)),
                const SizedBox(width: 5),
                Text(
                  '$_mbps Mbps',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ],
              if (_path != null) ...[
                const SizedBox(width: 10),
                const Icon(Icons.fiber_manual_record, size: 11, color: _red),
                const SizedBox(width: 3),
                Text(fmtSize(_recordBytes), style: const TextStyle(color: Colors.white, fontSize: 12)),
              ],
            ],
          ),
          if (_statusOpen && !_test) ...[const SizedBox(height: 4), Text(_detailText, style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.35))],
        ],
      ),
    ),
  );

  Widget _titlePill(bool onAir) => GestureDetector(
    onTap: _editTitle,
    child: _glass(
      padding: const EdgeInsets.fromLTRB(16, 9, 14, 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              _title.text.trim().isEmpty ? 'Add a title' : _title.text.trim(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontSize: onAir ? 13 : 14.5, fontWeight: FontWeight.w700),
            ),
          ),
          if (!onAir) ...[const SizedBox(width: 8), const Icon(Icons.edit_outlined, color: Colors.white70, size: 16)],
        ],
      ),
    ),
  );

  /// Problems that need the person: the website refused "we are live", or the connection dropped.
  List<Widget> _banners() {
    Widget banner(IconData icon, Color color, String text, {VoidCallback? retry}) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      constraints: const BoxConstraints(maxWidth: 460),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 12.5, color: Brand.brownDark)),
          ),
          if (retry != null) TextButton(onPressed: retry, child: const Text('Try again')),
        ],
      ),
    );
    return [
      if (_statusProblem != null) banner(Icons.cloud_off_rounded, _red, _statusProblem!, retry: () => _reportLive()),
      if (_streamOff) banner(Icons.fiber_manual_record, _red, '$_streamOffWhy The phone is still recording: press End when the programme is over.'),
      if (_conn == 'failed' && !_streamOff) banner(Icons.wifi_off_rounded, _red, 'Not reaching Facebook. $_reason The phone is still recording and keeps trying by itself.', retry: _retry),
      if (_audOn && _aud!.note.isNotEmpty && _aud!.comments.isEmpty) banner(Icons.chat_bubble_outline_rounded, Brand.gold, 'Comments: ${_aud!.note}'),
      if (_conn == 'retrying') banner(Icons.sync_rounded, Brand.gold, 'Reconnecting to Facebook… The phone is still recording.'),
    ];
  }

  Widget _problem() => Container(
    constraints: const BoxConstraints(maxWidth: 380),
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _needsPermission ? 'The app needs the camera and microphone to go live.' : _error!,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.brownDark, fontSize: 14.5, height: 1.4),
        ),
        const SizedBox(height: 8),
        if (_needsPermission)
          TextButton(
            onPressed: () async {
              if (await _engine.permissions()) {
                setState(() => _needsPermission = false);
                _sub ??= _engine.events.listen(_onEvent);
                await _openCamera();
              } else if (mounted) {
                toast(context, 'Allow the camera and microphone for Al-Asad Admin in the phone\'s Settings › Apps.');
              }
            },
            child: const Text('Allow'),
          )
        else
          TextButton(onPressed: () => Navigator.maybePop(context), child: const Text('Close')),
      ],
    ),
  );

  Widget _glass({required Widget child, EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7), Color color = _scrim}) => Container(
    padding: padding,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(30)),
    child: child,
  );

  Widget _circle(IconData icon, VoidCallback? onTap, {String tip = '', Color color = _scrim, double size = 46}) => Tooltip(
    message: tip,
    child: Material(
      color: color,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: Colors.white, size: size * 0.48),
        ),
      ),
    ),
  );

  /// Private test: what this phone and Facebook each say, side by side, so a failed test shows where it stops.
  void _testCheck() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: LiveTestPreview(service: _svc, play: false, phone: _phoneState),
        ),
      ),
    );
  }

  Widget _input(TextEditingController c, String hint, {bool rtl = false}) => TextField(
    controller: c,
    textDirection: rtl ? TextDirection.rtl : null,
    style: TextStyle(fontSize: 15, color: Brand.brownDark, fontFamily: rtl ? 'Tajawal' : null),
    decoration: InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Brand.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Brand.line),
      ),
    ),
  );

  Widget _switch(String label, bool value, ValueChanged<bool> onChanged) => Row(
    children: [
      Expanded(
        child: Text(label, style: const TextStyle(fontSize: 14, color: Brand.brownDark)),
      ),
      Switch(value: value, activeThumbColor: Colors.white, activeTrackColor: Brand.gold, onChanged: onChanged),
    ],
  );

  Widget _ended() {
    final has = _path != null && File(_path!).existsSync();
    final mins = _length.inSeconds / 60;
    String est(int bitrate) => fmtSize((mins * 60 * (bitrate + videoAudioBitrate) / 8).round());
    final canOriginal = _bytes > 0 && _bytes <= VideoUploader.maxBytes;
    Widget option(String id, String title, String note) {
      final on = _quality == id;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _quality = id),
          child: Container(
            margin: const EdgeInsets.all(4),
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(color: on ? Brand.brownDark : Brand.sand, borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: on ? Colors.white : Brand.brownDark),
                ),
                const SizedBox(height: 2),
                Text(note, style: TextStyle(fontSize: 12, color: on ? const Color(0xFFE9DCC8) : Brand.muted)),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Brand.sand,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _offline ? 'RECORDING ENDED' : (_test ? 'LIVE ENDED · PRIVATE TEST' : 'LIVE ENDED'),
                        style: const TextStyle(color: Brand.gold, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.6),
                      ),
                    ),
                    if (!has)
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded, color: Brand.brownDark),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _title.text.trim(),
                  style: const TextStyle(fontFamily: 'Agency', fontSize: 30, color: Brand.brownDark, height: 1.1),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                  child: Column(
                    children: [
                      Row(children: [_stat(fmtClock(_length), 'Length'), if (has) _stat(fmtSize(_bytes), 'Saved on phone')]),
                      if (has) ...[
                        const SizedBox(height: 10),
                        Text('${_recordHeight}p ${_portrait ? 'portrait' : 'landscape'}, with logo and lower third', style: const TextStyle(fontSize: 12.5, color: Brand.muted)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (has) ...[
                  FormSection(
                    title: 'Save to website',
                    note: 'Adds it to Videos so people can watch and download it. You choose the playlist and the notification on the next page.',
                    children: [
                      Row(children: [option('small', 'Smaller file', '480p · about ${est(600000)}'), option('clear', 'Clearer', '720p · about ${est(1270000)}')]),
                      if (canOriginal) Row(children: [option('original', 'Original quality', '${_recordHeight}p · ${fmtSize(_bytes)} · for special recordings')]),
                    ],
                  ),
                  SizedBox(
                    height: 56,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Brand.brownDark, shape: const StadiumBorder()),
                      onPressed: _saveToWebsite,
                      child: Text(_opened ? 'Open the upload again' : 'Save to website', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        _galleryNote.startsWith('Saved') ? Icons.check_circle_rounded : Icons.photo_library_outlined,
                        size: 18,
                        color: _galleryNote.startsWith('Saved') ? const Color(0xFF2E7D4F) : Brand.brown,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_galleryNote.isEmpty ? 'Putting it in the Gallery…' : _galleryNote, style: const TextStyle(fontSize: 13, color: Brand.brown)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => pushFull(context, const RecordingsScreen()),
                        child: const Text(
                          'All recordings',
                          style: TextStyle(color: Brand.brown, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          'Done',
                          style: TextStyle(color: Brand.brown, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ] else
                  GoldButton('Done', onTap: () => Navigator.pop(context)),
                if (_test && !_offline) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF6E5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE9C987)),
                    ),
                    child: const Text(
                      'This was a private test: Facebook removes it and nobody else saw it. Choose Public on the next live to go out to everyone.',
                      style: TextStyle(fontSize: 13, color: Brand.brownDark, height: 1.45),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _red, shape: const StadiumBorder()),
                    onPressed: _again,
                    child: Text(
                      _offline ? 'Record again' : 'Go live again',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat(String big, String small) => Expanded(
    child: Column(
      children: [
        Text(
          big,
          style: const TextStyle(fontFamily: 'Agency', fontSize: 30, color: Brand.gold),
        ),
        Text(small, style: const TextStyle(fontSize: 12.5, color: Brand.muted)),
      ],
    ),
  );
}

/// Choose, change or remove the broadcast logo (anyone who may go live).
class LogoPicker extends StatefulWidget {
  const LogoPicker({super.key, required this.service, required this.settings, required this.onChanged});
  final LiveService service;
  final LiveSettings settings;
  final VoidCallback onChanged;
  @override
  State<LogoPicker> createState() => _LogoPickerState();
}

class _LogoPickerState extends State<LogoPicker> {
  bool _busy = false;
  LiveSettings get s => widget.settings;

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
      widget.onChanged();
    } catch (e) {
      if (mounted) toast(context, e is AdminApiException ? e.message : (e is UploadException ? e.message : plainError(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    await _run(() async {
      final dataUrl = await compute(encodeLiveLogo, bytes);
      if (dataUrl == null) throw UploadException('That picture could not be used. Try a PNG (best for a logo) or a JPG.');
      await widget.service.saveLogo(s, dataUrl, s.logoChip);
    });
  }

  @override
  Widget build(BuildContext context) {
    final custom = s.logo.isNotEmpty;
    Widget preview;
    if (custom) {
      Uint8List? b;
      try {
        b = base64Decode(s.logo.substring(s.logo.indexOf(',') + 1));
      } catch (_) {}
      preview = b == null ? const SizedBox(height: 40) : Image.memory(b, height: 40);
    } else {
      // The foundation imprint: a full-frame design, shown on a dark sample so its white logo reads.
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          color: const Color(0xFF2D5A3F),
          child: Image.asset('assets/images/live_imprint_land.png', height: 54, width: 96, fit: BoxFit.cover),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: s.logoChip ? Colors.white : const Color(0xFF6E6152),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Brand.line),
          ),
          child: Row(
            children: [
              preview,
              const Spacer(),
              Text(custom ? 'Your logo' : 'Foundation imprint · fits the screen', style: TextStyle(color: s.logoChip ? Brand.muted : Colors.white70, fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (custom)
          Row(
            children: [
              Expanded(
                child: Text('White box behind it', style: TextStyle(fontSize: 13.5, color: Brand.brownDark)),
              ),
              Switch(value: s.logoChip, activeThumbColor: Colors.white, activeTrackColor: Brand.gold, onChanged: _busy ? null : (v) => _run(() => widget.service.saveLogo(s, s.logo, v))),
            ],
          ),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(onPressed: _busy ? null : _pick, icon: const Icon(Icons.upload_rounded, size: 18), label: Text(custom ? 'Change logo' : 'Upload a logo')),
            if (custom) TextButton(onPressed: _busy ? null : () => _run(() => widget.service.saveLogo(s, '', true)), child: const Text('Use the foundation imprint')),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
          ],
        ),
      ],
    );
  }
}

/// A logo picture as a data: URL: fitted within 800 x 300, PNG kept as PNG (see-through parts),
/// at most 512 KB. Null when it cannot be read or stays too large.
String? encodeLiveLogo(List<int> bytes) {
  final src = img.decodeImage(Uint8List.fromList(bytes));
  if (src == null) return null;
  var im = img.bakeOrientation(src);
  final scale = [800 / im.width, 300 / im.height, 1.0].reduce((a, b) => a < b ? a : b);
  if (scale < 1) im = img.copyResize(im, width: (im.width * scale).round(), height: (im.height * scale).round(), interpolation: img.Interpolation.average);
  List<int> out;
  String mime;
  if (im.hasAlpha) {
    out = img.encodePng(im, level: 9);
    mime = 'image/png';
  } else {
    out = img.encodeJpg(im, quality: 90);
    mime = 'image/jpeg';
  }
  if (out.length > 512 * 1024) return null;
  return 'data:$mime;base64,${base64Encode(out)}';
}

// ---- Live settings ---------------------------------------------------------------------

class LiveSettingsScreen extends StatefulWidget {
  const LiveSettingsScreen({super.key, required this.service, required this.settings});
  final LiveService service;
  final LiveSettings settings;
  @override
  State<LiveSettingsScreen> createState() => _LiveSettingsScreenState();
}

class _LiveSettingsScreenState extends State<LiveSettingsScreen> {
  LiveSettings get s => widget.settings;
  bool _busy = false;

  Future<void> _run(Future<void> Function() job, String done) async {
    setState(() => _busy = true);
    try {
      await job();
      if (mounted) toast(context, done);
    } catch (e) {
      if (mounted) toast(context, e is AdminApiException ? e.message : plainError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _replaceKey() async {
    final c = TextEditingController();
    final key = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Facebook stream key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'In Facebook, open Live Producer, choose "Streaming software" and "Use a persistent stream key", then copy the key and paste it here.',
              style: TextStyle(fontSize: 13, color: Brand.brown),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(hintText: 'FB-…'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (key == null || key.trim().isEmpty) return;
    await _run(() => widget.service.saveKey(s, key), 'Stream key saved.');
  }

  Future<void> _editSpeaker([int? index]) async {
    final cur = index == null ? null : s.speakers[index];
    final name = TextEditingController(text: cur?.name ?? '');
    final topic = TextEditingController(text: cur?.topic ?? '');
    var lang = cur?.lang ?? 'en';
    final res = await showDialog<LiveSpeaker>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(cur == null ? 'Add speaker' : 'Edit speaker'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: topic,
                decoration: const InputDecoration(labelText: 'Topic or programme (optional)'),
              ),
              const SizedBox(height: 12),
              Segmented(options: _langs, value: lang, onChanged: (v) => set(() => lang = v)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(d, LiveSpeaker(name: name.text.trim(), topic: topic.text.trim(), lang: lang)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (res == null || res.name.isEmpty) return;
    final list = [...s.speakers];
    if (index == null) {
      list.add(res);
    } else {
      list[index] = res;
    }
    await _run(() => widget.service.saveSpeakers(s, list), 'Speakers saved.');
  }

  Future<void> _removeSpeaker(int i) async {
    final list = [...s.speakers]..removeAt(i);
    await _run(() => widget.service.saveSpeakers(s, list), 'Speaker removed.');
  }

  // ---- platforms and path ----------------------------------------------------------------

  Map<String, dynamic> _d(String id) => s.destinations[id] ?? const {};

  Future<void> _savePlatforms(Map<String, Map<String, dynamic>> change, {String? path}) => _run(() => widget.service.saveDestinations(s, destinations: change, path: path ?? s.path), 'Saved.');

  /// YouTube's or TikTok's fixed stream key (Instagram's is typed for each live).
  Future<void> _platformKey(String id, String label, String defaultServer, String help) async {
    final server = TextEditingController(text: '${_d(id)['server'] ?? defaultServer}');
    final key = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('$label stream key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(help, style: const TextStyle(fontSize: 13, color: Brand.brown)),
            const SizedBox(height: 12),
            TextField(
              controller: server,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Server (rtmp:// or rtmps://)'),
            ),
            TextField(
              controller: key,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Stream key'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || key.text.trim().isEmpty) return;
    final sv = server.text.trim();
    if (!sv.startsWith('rtmp://') && !sv.startsWith('rtmps://')) {
      if (mounted) toast(context, 'The server must start with rtmp:// or rtmps://');
      return;
    }
    await _savePlatforms({
      id: {'on': true, 'server': sv, 'key': key.text.trim()},
    });
  }

  Widget _platforms() {
    const help = {
      'youtube': 'In YouTube Studio, choose Go live, then Stream. Copy the stream key (and the server if it differs). It stays the same for every live.',
      'tiktok': 'TikTok gives a server and a key once your account has LIVE access. If TikTok changes the key for each live, leave this empty and paste it on the Go live screen instead.',
    };
    String status(String id) {
      final d = _d(id);
      return switch (id) {
        'facebook' => s.pageMode ? 'Connected to the Page' : (s.keySet ? 'Key saved' : 'No key yet'),
        'instagram' when s.connected(id) => 'Connected: each live is made automatically',
        'tiktok' when s.connected(id) => 'Connected: each live is made automatically',
        'instagram' => 'Paste the key on the Go live screen each time (Live Producer on instagram.com)',
        'youtube' when s.youtubeConnected => 'Connected to ${s.youtube['channelTitle'] ?? 'the channel'}: each live is made automatically',
        'youtube' when s.youtubeError.isNotEmpty => 'Connection problem: ${s.youtubeError}. ${d['ready'] == true ? 'The saved key is used meanwhile' : 'Add a key as a backup'}',
        _ => d['ready'] == true ? 'Key saved ${d['keyHint'] ?? ''}' : 'No key yet',
      };
    }

    final relay = s.path == 'relay';
    return FormSection(
      title: 'Platforms',
      icon: Icons.cell_tower_rounded,
      note: 'Switch on where lives usually go. You can still choose for each live on the Go live screen. A private test goes to Facebook only.',
      children: [
        for (final (id, label) in livePlatforms)
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                    ),
                    Text(status(id), style: const TextStyle(fontSize: 12, color: Brand.muted)),
                    if (s.canManage && (id == 'youtube' || id == 'tiktok') && !s.connected(id))
                      GestureDetector(
                        onTap: _busy ? null : () => _platformKey(id, label, id == 'youtube' ? 'rtmps://a.rtmps.youtube.com:443/live2' : '', help[id]!),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            _d(id)['ready'] == true ? 'Replace key' : 'Add key',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Brand.gold),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Switch(
                value: id == 'facebook' ? _d(id)['on'] != false : _d(id)['on'] == true,
                activeThumbColor: Colors.white,
                activeTrackColor: Brand.gold,
                onChanged: _busy || !s.canManage
                    ? null
                    : (v) => _savePlatforms({
                        id: {'on': v},
                      }),
              ),
            ],
          ),
        const Divider(color: Brand.line),
        const Text(
          'How the phone sends it',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
        ),
        const SizedBox(height: 6),
        Segmented(
          options: const [('direct', 'Direct', Icons.call_split_rounded), ('relay', 'Relay', Icons.hub_outlined)],
          value: s.path,
          onChanged: (v) {
            if (!s.canManage || _busy || v == s.path) return;
            if (v == 'relay' && !s.relayReady) {
              toast(context, 'The relay is not set up on the website yet.');
              return;
            }
            _savePlatforms({}, path: v);
          },
        ),
        const SizedBox(height: 6),
        Text(
          relay
              ? 'Relay: the phone sends ONE stream to the foundation\'s Cloudflare relay, which passes it on to every platform. Best on weak or mobile internet. Costs about \$1 per 1,000 platform-minutes.'
              : 'Direct: the phone sends to each platform itself. Free, but each platform uses the phone\'s upload again (about 3.2 Mbps each at 720p, 5.2 at 1080p).',
          style: const TextStyle(fontSize: 12.5, color: Brand.muted, height: 1.35),
        ),
      ],
    );
  }

  Future<void> _toggleAllowed(String uid, bool on) async {
    final list = {...s.allowed};
    on ? list.add(uid) : list.remove(uid);
    await _run(() => widget.service.saveAllowed(s, list.toList()), on ? 'Allowed to go live.' : 'No longer allowed to go live.');
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Live settings',
      padBottom: 40,
      children: [
        if (_busy) const LinearProgressIndicator(color: Brand.gold, minHeight: 2),
        FormSection(
          title: 'Facebook Page',
          icon: Icons.live_tv_outlined,
          note: s.pageMode
              ? 'Each live is made on the Page automatically. Only Super Admins (and admins they allow) can go live.'
              : 'Paste the persistent stream key from Facebook Live Producer once. Only Super Admins (and admins they allow) can go live. The key stays hidden.',
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.pageMode ? 'Connected to the Facebook Page (set up on the web admin)' : (s.keySet ? 'Key saved ${s.keyHint}' : 'No key yet'),
                    style: const TextStyle(fontSize: 14, color: Brand.brownDark),
                  ),
                ),
                if (s.canManage && !s.pageMode) TextButton(onPressed: _busy ? null : _replaceKey, child: Text(s.keySet ? 'Replace' : 'Add key')),
              ],
            ),
          ],
        ),
        _platforms(),
        FormSection(
          title: 'Logo on the picture',
          children: [LogoPicker(service: widget.service, settings: s, onChanged: () => setState(() {}))],
        ),
        FormSection(
          title: 'Saved speakers',
          children: [
            for (var i = 0; i < s.speakers.length; i++)
              Row2(
                dense: true,
                title: s.speakers[i].name,
                subtitle: [
                  s.speakers[i].topic,
                  const {'en': 'English', 'ha': 'Hausa', 'ar': 'Arabic'}[s.speakers[i].lang],
                ].whereType<String>().where((x) => x.isNotEmpty).join(' · '),
                onTap: s.canManage ? () => _editSpeaker(i) : null,
                trailing: s.canManage ? IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: _busy ? null : () => _removeSpeaker(i)) : null,
              ),
            if (s.canManage) TextButton.icon(onPressed: _busy ? null : () => _editSpeaker(), icon: const Icon(Icons.add_rounded), label: const Text('Add speaker')),
          ],
        ),
        FormSection(
          title: 'Who can go live',
          note: 'Anyone with the stream key can broadcast on the Page, so only Super Admins, and the admins you allow here, can go live or use Live control.',
          children: [
            if (s.admins.isEmpty)
              Text(s.fromServer ? 'Super Admins.' : 'Super Admins. Allowing other admins comes with the website update.', style: const TextStyle(color: Brand.brown))
            else
              for (final a in s.admins)
                Row(
                  children: [
                    Expanded(
                      child: Text('${a['name'] ?? a['uid']}', style: const TextStyle(color: Brand.brownDark)),
                    ),
                    Switch(
                      value: a['allowed'] == true || s.allowed.contains(a['uid']),
                      activeThumbColor: Colors.white,
                      activeTrackColor: Brand.gold,
                      onChanged: _busy || !s.canManage
                          ? null
                          : (v) async {
                              a['allowed'] = v;
                              await _toggleAllowed('${a['uid']}', v);
                            },
                    ),
                  ],
                ),
          ],
        ),
      ],
    );
  }
}

// ---- Live control (a second admin's phone) ------------------------------------------------

class LiveControlScreen extends StatefulWidget {
  const LiveControlScreen({super.key});
  @override
  State<LiveControlScreen> createState() => _LiveControlScreenState();
}

class _LiveControlScreenState extends State<LiveControlScreen> {
  late final LiveService _svc = LiveService(AdminScope.read(context));
  LiveSettings? _s;
  Map<String, dynamic>? _state;
  bool _missing = false;
  String? _error;
  Timer? _poll;
  int _rev = -1;
  bool _dirty = false;
  bool _busy = false;
  Uint8List? _preview;
  AudienceFeed? _aud;

  final _title = TextEditingController();
  final _name = TextEditingController();
  final _topic = TextEditingController();
  final _tag = TextEditingController();
  bool _showTag = false;
  String _lang = 'en';
  bool _showLower = false;
  bool _showLogo = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
    for (final c in [_title, _name, _topic, _tag]) {
      c.addListener(() {
        if (!_dirty) setState(() => _dirty = true);
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _aud?.dispose();
    for (final c in [_title, _name, _topic, _tag]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final s = await _svc.load();
      if (!mounted) return;
      setState(() => _s = s);
      if (!s.canGoLive) return;
      await _refresh();
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    }
  }

  Future<void> _refresh() async {
    try {
      final st = await _svc.state();
      if (!mounted) return;
      if (st == null) {
        setState(() => _missing = true);
        _poll?.cancel();
        return;
      }
      final rev = (st['rev'] as num?)?.toInt() ?? 0;
      if (rev == _rev && _state != null) return;
      _rev = rev;
      _apply(st, keepEdits: _dirty);
    } catch (e) {
      if (mounted && _state == null) setState(() => _error = plainError(e));
    }
  }

  void _apply(Map<String, dynamic> st, {bool keepEdits = false}) {
    final o = LiveOverlay.from(st);
    // Viewers and comments only for a public live.
    final public = st['state'] == 'live' && st['test'] != true;
    if (public && _aud == null) {
      _aud = AudienceFeed(_svc)..start();
    } else if (!public && _aud != null) {
      _aud!.dispose();
      _aud = null;
    }
    setState(() {
      _state = st;
      _showLower = o.showLower;
      _showLogo = o.showLogo;
      _showTag = o.showTag;
      if (!keepEdits) {
        _title.text = '${st['title'] ?? ''}';
        _name.text = o.name;
        _topic.text = o.topic;
        _tag.text = o.tag;
        _lang = o.lang;
        _dirty = false;
      }
    });
    _renderPreview();
  }

  LiveOverlay get _overlay => LiveOverlay(showLogo: _showLogo, showLower: _showLower, name: _name.text, topic: _topic.text, lang: _lang, showTag: _showTag, tag: _tag.text);

  Future<void> _renderPreview() async {
    final png = await OverlayPainter.render(_overlay, width: 640, height: 360);
    if (mounted) setState(() => _preview = png);
  }

  Future<void> _send(Map<String, dynamic> patch) async {
    setState(() => _busy = true);
    try {
      final st = await _svc.patchState(patch, baseRev: _rev);
      if (st != null) {
        _rev = (st['rev'] as num?)?.toInt() ?? _rev;
        _dirty = false;
        _apply(st);
      }
      HapticFeedback.selectionClick();
    } catch (e) {
      if (mounted) toast(context, e is AdminApiException ? e.message : plainError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final st = _state;
    final live = st != null && st['state'] == 'live';
    return AdminPage(
      title: 'Live control',
      padBottom: 40,
      children: [
        if (_error != null)
          ErrorPanel(_error!)
        else if (s == null)
          const SkeletonCard(rows: 4)
        else if (!s.canGoLive)
          const EmptyPanel('Only Super Admins, and the admins they allow, can use Live control.', icon: Icons.lock_outline_rounded)
        else if (_missing)
          const EmptyPanel('Live control works once the website update for live broadcasts is published.', icon: Icons.cloud_off_outlined)
        else if (st == null)
          const SkeletonCard(rows: 4)
        else if (!live) ...[
          const EmptyPanel('Nobody is live right now. This page updates by itself when a live starts.', icon: Icons.live_tv_outlined),
          const SizedBox(height: 14),
          NextLiveCard(service: _svc, settings: s),
        ] else ...[
          if (st['test'] == true) LiveTestPreview(service: _svc),
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0xFF5A4A38), Color(0xFF2A2116)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                      ),
                    ),
                    if (_preview != null) Image.memory(_preview!, fit: BoxFit.cover, gaplessPlayback: true),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(6)),
                        child: const Text(
                          '● LIVE',
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_aud != null) AudienceCard(feed: _aud!),
          FormSection(
            title: 'On the picture',
            note: 'Changes show on the live within about 2 seconds.',
            children: [
              _switch('Lower third', _showLower, (v) {
                setState(() => _showLower = v);
                _send({
                  'lowerThird': {'show': v},
                });
              }),
              _switch('Imprint / logo', _showLogo, (v) {
                setState(() => _showLogo = v);
                _send({
                  'logo': {'show': v},
                });
              }),
              _switch('Programme tag', _showTag, (v) {
                setState(() => _showTag = v);
                _send({
                  'tag': {'show': v && _tag.text.trim().isNotEmpty, 'text': _tag.text.trim()},
                });
              }),
            ],
          ),
          FormSection(
            title: 'Lower third and title',
            children: [
              if (s.speakers.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final sp in s.speakers)
                      ActionChip(
                        label: Text(sp.name, style: const TextStyle(fontSize: 12.5)),
                        onPressed: () {
                          _name.text = sp.name;
                          _topic.text = sp.topic;
                          setState(() => _lang = sp.lang);
                          _renderPreview();
                        },
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                textDirection: _lang == 'ar' ? TextDirection.rtl : null,
                decoration: const InputDecoration(labelText: 'Speaker\'s name'),
                onChanged: (_) => _renderPreview(),
              ),
              TextField(
                controller: _topic,
                textDirection: _lang == 'ar' ? TextDirection.rtl : null,
                decoration: const InputDecoration(labelText: 'Topic (optional)'),
                onChanged: (_) => _renderPreview(),
              ),
              const SizedBox(height: 10),
              Segmented(
                options: _langs,
                value: _lang,
                onChanged: (v) {
                  setState(() {
                    _lang = v;
                    _dirty = true;
                  });
                  _renderPreview();
                },
              ),
              TextField(
                controller: _tag,
                textDirection: _lang == 'ar' ? TextDirection.rtl : null,
                decoration: const InputDecoration(labelText: 'Programme tag, top left (optional)'),
                onChanged: (_) => _renderPreview(),
              ),
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title (app and recording)'),
              ),
              const SizedBox(height: 14),
              GoldButton(
                'Update the live',
                busy: _busy,
                onTap: () => _send({
                  'title': _title.text.trim(),
                  'lowerThird': {'show': _name.text.trim().isNotEmpty, 'name': _name.text.trim(), 'topic': _topic.text.trim(), 'lang': _lang},
                  'tag': {'show': _showTag && _tag.text.trim().isNotEmpty, 'text': _tag.text.trim()},
                }),
              ),
            ],
          ),
          if ('${st['updatedByName'] ?? st['updatedBy'] ?? ''}'.isNotEmpty) Text('Last change by ${st['updatedByName'] ?? st['updatedBy']}', style: const TextStyle(fontSize: 12, color: Brand.muted)),
        ],
      ],
    );
  }

  Widget _switch(String label, bool value, ValueChanged<bool> onChanged) => Row(
    children: [
      Expanded(
        child: Text(label, style: const TextStyle(fontSize: 14.5, color: Brand.brownDark)),
      ),
      Switch(value: value, activeThumbColor: Colors.white, activeTrackColor: Brand.gold, onChanged: _busy ? null : onChanged),
    ],
  );
}

/// The next planned live: the website reminds the team 15 minutes before; going live clears it.
class NextLiveCard extends StatefulWidget {
  const NextLiveCard({super.key, required this.service, required this.settings});
  final LiveService service;
  final LiveSettings settings;
  @override
  State<NextLiveCard> createState() => _NextLiveCardState();
}

class _NextLiveCardState extends State<NextLiveCard> {
  bool _busy = false;

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String when(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${_months[d.month - 1]}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  Future<void> _edit() async {
    final n = widget.settings.next;
    final title = TextEditingController(text: '${n?['title'] ?? ''}');
    var at = n?['at'] is num ? DateTime.fromMillisecondsSinceEpoch((n!['at'] as num).toInt()) : DateTime.now().add(const Duration(days: 1));
    var portrait = n?['orientation'] == 'portrait';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Brand.sand,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Plan the next live',
                style: TextStyle(fontFamily: 'Agency', fontSize: 24, color: Brand.brownDark),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Title, e.g. Karatun Mako'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.event_outlined),
                label: Text(when(at)),
                onPressed: () async {
                  final d = await showDatePicker(context: c, initialDate: at, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 89)));
                  if (d == null || !c.mounted) return;
                  final t = await showTimePicker(context: c, initialTime: TimeOfDay.fromDateTime(at));
                  if (t == null) return;
                  set(() => at = DateTime(d.year, d.month, d.day, t.hour, t.minute));
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Upright (portrait) picture'),
                value: portrait,
                activeThumbColor: Brand.gold,
                onChanged: (v) => set(() => portrait = v),
              ),
              const SizedBox(height: 8),
              GoldButton('Save plan', icon: Icons.check_rounded, onTap: () => Navigator.pop(c, true)),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (at.isBefore(DateTime.now())) return toast(context, 'Choose a time in the future.');
    if (title.text.trim().isEmpty) return toast(context, 'Give the live a title.');
    await _save(at: at, title: title.text.trim(), orientation: portrait ? 'portrait' : 'landscape');
  }

  Future<void> _save({DateTime? at, String title = '', String orientation = 'landscape'}) async {
    setState(() => _busy = true);
    try {
      await widget.service.schedule(widget.settings, at: at, title: title, orientation: orientation);
      if (mounted) toast(context, at == null ? 'Plan removed.' : 'Planned. The team gets a reminder 15 minutes before.');
    } catch (e) {
      if (mounted) toast(context, e is AdminApiException ? e.message : plainError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.settings.next;
    final at = n?['at'] is num ? DateTime.fromMillisecondsSinceEpoch((n!['at'] as num).toInt()) : null;
    final title = '${n?['title'] ?? ''}';
    return FormSection(
      title: 'Next live',
      icon: Icons.event_outlined,
      note: 'The website and the team see what is planned. Everyone with alerts gets a reminder 15 minutes before.',
      children: [
        if (at == null)
          const Text('Nothing planned.', style: TextStyle(color: Brand.muted))
        else
          Text(
            '${title.isEmpty ? 'Live' : title} · ${when(at)}${n?['orientation'] == 'portrait' ? ' · upright' : ''}',
            style: const TextStyle(fontSize: 15, color: Brand.brownDark, fontWeight: FontWeight.w600),
          ),
        Row(
          children: [
            Expanded(
              child: GoldButton(at == null ? 'Plan a live' : 'Change', icon: Icons.edit_calendar_outlined, busy: _busy, onTap: _busy ? null : _edit),
            ),
            if (at != null) ...[const SizedBox(width: 10), Expanded(child: GoldButton('Remove', outline: true, onTap: _busy ? null : () => _save()))],
          ],
        ),
      ],
    );
  }
}
