import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/theme.dart';
import '../api.dart';
import '../live.dart';
import '../schema.dart';
import '../video_upload.dart';
import 'editor_screen.dart';
import 'kit.dart';
import 'scope.dart';

const _red = Color(0xFFD7372B);
const _green = Color(0xFF2F7A45);

const _langs = [('en', 'English', null), ('ha', 'Hausa', null), ('ar', 'العربية', null)];

/// Go live: set up (preview, title, lower third), on air (landscape), then the recording.
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

enum _Phase { loading, setup, onAir, ended }

class _LiveScreenState extends State<LiveScreen> {
  final _engine = LiveEngine();
  late final LiveService _svc = LiveService(AdminScope.read(context));
  LiveSettings? _s;
  _Phase _phase = _Phase.loading;
  String? _error;
  int? _texture;
  int _recordHeight = liveHeight;

  final _title = TextEditingController();
  final _name = TextEditingController();
  final _topic = TextEditingController();
  final _videoUrl = TextEditingController();
  String _lang = 'en';
  bool _showLower = true;
  bool _showLogo = true;
  bool _showOnSite = true;
  bool _notify = true;
  bool _record = true;
  bool _portrait = false;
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
  Timer? _poll;
  int _rev = -1;
  LiveOverlay _shown = const LiveOverlay();
  Timer? _overlayDebounce;
  String _lastEditor = '';

  // After the live
  String? _path;
  int _bytes = 0;
  Duration _length = Duration.zero;
  String _quality = 'small';
  bool _opened = false;
  bool _moving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
    for (final c in [_name, _topic]) {
      c.addListener(_overlayChanged);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _clock?.cancel();
    _poll?.cancel();
    _overlayDebounce?.cancel();
    if (_phase == _Phase.onAir) _engine.stop();
    _engine.close();
    _engine.keepScreenOn(false);
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    for (final c in [_title, _name, _topic, _videoUrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final s = await _svc.load();
      final prefs = await SharedPreferences.getInstance();
      _record = prefs.getBool('live_record') ?? true;
      _portrait = prefs.getBool('live_portrait') ?? false;
      if (!s.canGoLive) {
        setState(() {
          _s = s;
          _phase = _Phase.setup;
          _error = 'Only Super Admins, and the admins they allow, can go live.';
        });
        return;
      }
      if (s.speakers.isNotEmpty) _useSpeaker(s.speakers.first);
      if (!await _engine.permissions()) {
        setState(() {
          _s = s;
          _phase = _Phase.setup;
          _error = 'The app needs the camera and microphone to go live. Allow them in the phone\'s Settings, then open Go live again.';
        });
        return;
      }
      final r = await _engine.open(portrait: _portrait);
      _sub = _engine.events.listen(_onEvent);
      final dir = await LiveEngine.recordDir();
      _free = await LiveEngine.freeSpace(dir.path);
      if (!mounted) return;
      setState(() {
        _s = s;
        _texture = r.texture;
        _recordHeight = r.recordHeight;
        _phase = _Phase.setup;
      });
      _overlayChanged(now: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _phase = _Phase.setup;
          _error = '$e';
        });
      }
    }
  }

  /// Landscape (16:9, the default) or portrait (9:16): the camera restarts at the new shape.
  Future<void> _setPortrait(bool v) async {
    if (v == _portrait) return;
    setState(() {
      _portrait = v;
      _texture = null;
    });
    (await SharedPreferences.getInstance()).setBool('live_portrait', v);
    try {
      final r = await _engine.open(portrait: v);
      if (!mounted) return;
      setState(() {
        _texture = r.texture;
        _recordHeight = r.recordHeight;
      });
      _overlayChanged(now: true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _useSpeaker(LiveSpeaker sp) {
    _name.text = sp.name;
    _topic.text = sp.topic;
    setState(() => _lang = sp.lang);
    _overlayChanged();
  }

  LiveOverlay get _overlay => LiveOverlay(showLogo: _showLogo, showLower: _showLower, name: _name.text, topic: _topic.text, lang: _lang);

  void _overlayChanged({bool now = false}) {
    _overlayDebounce?.cancel();
    _overlayDebounce = Timer(now ? Duration.zero : const Duration(milliseconds: 350), () => _draw(_overlay));
  }

  Future<void> _draw(LiveOverlay o) async {
    if (_texture == null) return;
    try {
      final png = _portrait ? await OverlayPainter.render(o, width: liveHeight, height: liveWidth) : await OverlayPainter.render(o);
      await _engine.overlay(png);
      _shown = o;
    } catch (_) {}
  }

  // ---- live ---------------------------------------------------------------------------

  void _onEvent(Map<String, dynamic> e) {
    if (!mounted) return;
    switch (e['type']) {
      case 'connecting':
        setState(() => _conn = _conn == 'live' ? 'retrying' : 'connecting');
      case 'connected':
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
          _reason = e['type'] == 'auth' ? 'Facebook did not accept the stream key.' : '${e['reason'] ?? ''}';
        });
        // The phone tried for about two minutes: tell the website the live is over.
        _svc.status('ended', title: _title.text.trim(), reason: 'lost').catchError((Object _) => false);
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

  Future<void> _goLive() async {
    final s = _s;
    if (s == null || _starting) return;
    if (_title.text.trim().isEmpty) {
      toast(context, 'Please add a title first.');
      return;
    }
    setState(() => _starting = true);
    final data = AdminScope.read(context);
    try {
      final url = await _svc.streamUrl(s, title: _title.text.trim());
      String? recordPath;
      if (_record) {
        final dir = await LiveEngine.recordDir();
        if (_free >= 0 && _free < 1024 * 1024 * 1024) {
          if (!mounted) return;
          final go = await confirm(
            context,
            title: 'Little space left',
            message: 'This phone has ${fmtSize(_free)} free, enough for about ${(_free / (2.2 * 1073741824) * 60).floor()} minutes of recording. Go live anyway?',
            action: 'Go live',
          );
          if (!go) return;
        }
        final t = DateTime.now();
        String two(int n) => n.toString().padLeft(2, '0');
        recordPath = '${dir.path}/live_${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}.mp4';
      }
      await SystemChrome.setPreferredOrientations(_portrait ? [DeviceOrientation.portraitUp] : [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await _engine.keepScreenOn(true);
      HapticFeedback.mediumImpact();
      setState(() {
        _phase = _Phase.onAir;
        _conn = 'connecting';
        _reason = '';
        _startedAt = null;
        _recordBytes = 0;
      });
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _startedAt != null) setState(() => _elapsed = DateTime.now().difference(_startedAt!));
      });
      await _engine.start(url, recordPath);
      _path = recordPath;
      // Tell the website (it shows the live and sends the notification).
      _svc
          .status('live', title: _title.text.trim(), showOnSite: _showOnSite, notify: _notify, overlay: _overlay, portrait: _portrait)
          .then((ok) async {
            _serverOk = ok;
            if (ok) {
              _startPolling();
            } else if (_notify && data.can('push.send')) {
              await data.api.post('/api/admin/push', {'title': 'We are live now', 'body': _title.text.trim(), 'path': '/'});
            }
          })
          .catchError((Object e) {
            if (mounted) toast(context, 'The website could not be told about the live: $e');
          });
    } catch (e) {
      if (mounted) toast(context, e is AdminApiException ? e.message : 'Could not go live: $e');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final st = await _svc.state();
        if (st == null || !mounted) return;
        if (st['state'] == 'idle' && _phase == _Phase.onAir && _conn != 'connecting') {
          // Another admin ended the live (web admin or another phone): stop sending, keep the recording.
          await _finish(remote: true);
          if (mounted) toast(context, 'The live was ended by ${st['updatedByName'] ?? 'another admin'}.');
          return;
        }
        final rev = (st['rev'] as num?)?.toInt() ?? 0;
        if (rev == _rev) return;
        _rev = rev;
        final o = LiveOverlay.from(st);
        _lastEditor = '${st['updatedByName'] ?? st['updatedBy'] ?? ''}';
        if (!o.same(_shown)) {
          // Changed on another phone (Live control).
          _name.removeListener(_overlayChanged);
          _topic.removeListener(_overlayChanged);
          _name.text = o.name;
          _topic.text = o.topic;
          _name.addListener(_overlayChanged);
          _topic.addListener(_overlayChanged);
          setState(() {
            _lang = o.lang;
            _showLower = o.showLower;
            _showLogo = o.showLogo;
          });
          await _draw(o);
        }
        if ('${st['title'] ?? ''}'.isNotEmpty && st['title'] != _title.text) _title.text = '${st['title']}';
      } catch (_) {}
    });
  }

  /// A change made on this phone while live: show it and share it with Live control.
  Future<void> _localChange() async {
    final o = _overlay;
    await _draw(o);
    if (_serverOk) {
      final st = await _svc.patchState(o.toJson()).catchError((Object _) => null);
      if (st != null) _rev = (st['rev'] as num?)?.toInt() ?? _rev;
    }
  }

  Future<void> _end() async {
    final ok = await confirm(
      context,
      title: 'End the live for everyone?',
      message: 'Facebook viewers will see that the live has ended. Your recording is kept on the phone.',
      action: 'End live',
      danger: true,
    );
    if (!ok) return;
    await _finish();
  }

  /// Ends the live. [remote]: another admin ended it (web admin or another phone).
  Future<void> _finish({bool remote = false}) async {
    if (_phase != _Phase.onAir) return;
    _poll?.cancel();
    _clock?.cancel();
    final r = await _engine.stop();
    if (!remote) _svc.status('ended', title: _title.text.trim()).catchError((Object _) => false);
    await _engine.keepScreenOn(false);
    await _engine.close();
    await SystemChrome.setPreferredOrientations(const []);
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
  }

  // ---- after the live -----------------------------------------------------------------

  Future<void> _saveToWebsite() async {
    final path = _path;
    if (path == null || !File(path).existsSync()) {
      toast(context, 'The recording is no longer on this phone.');
      return;
    }
    final q = _quality == 'original' ? originalQuality : videoQualities.firstWhere((x) => x.id == _quality);
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    await pushFull(
      context,
      EditorScreen(
        def: collections['videos']!,
        preset: EditorPreset(
          values: {'title': _title.text.trim(), 'date': '${t.year}-${two(t.month)}-${two(t.day)}', 'category': _lang == 'ar' ? 'Arabic' : (_lang == 'ha' ? 'Hausa' : 'English')},
          video: ChosenVideo(File(path), path.split('/').last, _bytes),
          quality: q,
        ),
      ),
    );
    if (mounted) setState(() => _opened = true);
  }

  Future<void> _keepOnPhone({bool close = true}) async {
    final path = _path;
    if (path == null || !File(path).existsSync()) {
      if (close && mounted) Navigator.pop(context);
      return;
    }
    setState(() => _moving = true);
    try {
      final where = await _engine.toGallery(path, _title.text.trim().isEmpty ? 'Al-Asad Live' : _title.text.trim());
      if (!mounted) return;
      toast(context, 'Saved in $where');
      if (close) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, 'Could not move it to the Gallery: $e');
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  Future<void> _deleteRecording() async {
    final ok = await confirm(context, title: 'Delete the recording from this phone?', message: 'Do this only if it is saved on the website.', action: 'Delete', danger: true);
    if (!ok || _path == null) return;
    try {
      await File(_path!).delete();
    } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  // ---- screens ------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase != _Phase.onAir,
      onPopInvokedWithResult: (did, _) {
        if (!did && _phase == _Phase.onAir) _end();
      },
      child: switch (_phase) {
        _Phase.loading => const Scaffold(
          backgroundColor: Brand.sand,
          body: Center(child: CircularProgressIndicator(color: Brand.gold)),
        ),
        _Phase.setup => _setup(),
        _Phase.onAir => _onAir(),
        _Phase.ended => _ended(),
      },
    );
  }

  Widget _header(String title, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Row(
      children: [
        RoundButton(icon: Icons.close_rounded, onTap: () => Navigator.maybePop(context)),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'Agency', fontSize: 26, color: Brand.brownDark),
          ),
        ),
        trailing ?? const SizedBox(width: 44),
      ],
    ),
  );

  Widget _setup() {
    final s = _s;
    final data = AdminScope.of(context);
    return Scaffold(
      backgroundColor: Brand.sand,
      body: SafeArea(
        child: Column(
          children: [
            _header(
              'Go live',
              trailing: s != null && s.canManage
                  ? RoundButton(
                      icon: Icons.settings_outlined,
                      tooltip: 'Live settings',
                      onTap: () async {
                        await pushFull(context, LiveSettingsScreen(service: _svc, settings: s));
                        if (mounted) setState(() {});
                      },
                    )
                  : null,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  if (_error != null) ...[ErrorPanel(_error!), const SizedBox(height: 14)],
                  if (_texture != null)
                    Center(
                      child: SizedBox(
                        width: _portrait ? 220 : double.infinity,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: AspectRatio(
                            aspectRatio: _portrait ? 9 / 16 : 16 / 9,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                const ColoredBox(color: Colors.black),
                                Texture(textureId: _texture!),
                                Positioned(left: 12, top: 12, child: _chip('PREVIEW', const Color(0xCC2A2116))),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_texture != null) ...[
                    const SizedBox(height: 12),
                    Segmented(
                      options: const [('landscape', 'Landscape', Icons.stay_current_landscape_rounded), ('portrait', 'Portrait', Icons.stay_current_portrait_rounded)],
                      value: _portrait ? 'portrait' : 'landscape',
                      onChanged: (v) => _setPortrait(v == 'portrait'),
                    ),
                  ],
                  if (_texture != null && s != null) ...[
                    const SizedBox(height: 14),
                    FormSection(
                      title: 'Title',
                      note: 'Shown in our app, in the notification and on the recording. Facebook uses the Page\'s own post text.',
                      children: [_input(_title, 'For example: Tafsir Surah Al-Kahf · Session 13')],
                    ),
                    _lowerThirdCard(s),
                    FormSection(
                      title: 'Facebook Page',
                      icon: Icons.live_tv_outlined,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.pageMode ? 'Connected to the Page: each live is made on Facebook with this title' : (s.keySet ? 'Stream key saved ${s.keyHint}' : 'No stream key yet'),
                                style: const TextStyle(color: Brand.brown, fontSize: 13.5),
                              ),
                            ),
                            _chip(s.ready ? 'Ready' : 'Needs key', s.ready ? _green : _red),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _switch('Show the live in our app', _showOnSite, (v) => setState(() => _showOnSite = v)),
                        _switch('Notify app users when we go live', _notify, (v) => setState(() => _notify = v)),
                        _switch('Save a copy on this phone', _record, (v) async {
                          setState(() => _record = v);
                          (await SharedPreferences.getInstance()).setBool('live_record', v);
                        }),
                      ],
                    ),
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 12.5, color: Brand.muted, height: 1.5),
                        children: [
                          const TextSpan(
                            text: 'Plug the phone in',
                            style: TextStyle(fontWeight: FontWeight.w700, color: Brand.brown),
                          ),
                          TextSpan(
                            text: _portrait ? ' before going live. Portrait suits phone viewers; landscape suits lectures. ' : ' before going live. The live screen turns sideways (landscape). ',
                          ),
                          if (_record) TextSpan(text: 'The copy is ${_recordHeight}p with the logo and lower third, about ${_recordHeight >= 1080 ? '2.2' : '1.4'} GB an hour. '),
                          if (_free >= 0) TextSpan(text: 'Free space: ${fmtSize(_free)}.'),
                        ],
                      ),
                    ),
                    if (!s.fromServer)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text('Test build: the stream key and speakers are kept on this phone until the website update is published.', style: TextStyle(fontSize: 12, color: Brand.gold)),
                      ),
                  ],
                ],
              ),
            ),
            if (_texture != null && s != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 58,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _red, shape: const StadiumBorder()),
                    onPressed: s.ready && !_starting ? _goLive : null,
                    icon: _starting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.circle, size: 14),
                    label: Text(
                      s.keySet ? 'Go live' : (s.canManage ? 'Add the stream key in settings first' : 'A Super Admin must add the stream key'),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            if (data.profile == null) const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }

  Widget _lowerThirdCard(LiveSettings s) => FormSection(
    title: 'Lower third',
    note: 'The speaker\'s name and the topic, at the bottom of the picture.',
    children: [
      if (s.speakers.isNotEmpty) ...[
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final sp in s.speakers)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    label: Text(sp.name, style: const TextStyle(fontSize: 12.5)),
                    backgroundColor: _name.text == sp.name ? const Color(0xFFFDF3E4) : Colors.white,
                    side: BorderSide(color: _name.text == sp.name ? Brand.gold : Brand.line),
                    onPressed: () => _useSpeaker(sp),
                  ),
                ),
            ],
          ),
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
          setState(() => _lang = v);
          _overlayChanged(now: true);
        },
      ),
      _switch('Show the lower third', _showLower, (v) {
        setState(() => _showLower = v);
        _overlayChanged(now: true);
      }),
    ],
  );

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

  Widget _chip(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
    child: Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4),
    ),
  );

  Widget _onAir() {
    final live = _conn == 'live';
    final label = switch (_conn) {
      'live' => fmtClock(_elapsed),
      'retrying' => 'Reconnecting…',
      'failed' => 'Stopped',
      _ => 'Connecting…',
    };
    final net = _bps > 0 ? '${(_bps / 1000000).toStringAsFixed(1)} Mbps${_throughput.isEmpty || _throughput == 'unknown' ? '' : ' · $_throughput'}' : '';
    final status = [
      if (net.isNotEmpty) 'Upload $net · quality adjusts by itself',
      if (_path != null) 'Recording ${fmtSize(_recordBytes)}${_free >= 0 ? ' · ${fmtSize((_free - _recordBytes).clamp(0, _free))} left' : ''}',
      if (_lastEditor.isNotEmpty) 'Last change: $_lastEditor',
    ].join(' · ');
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_texture != null)
            Center(
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Texture(textureId: _texture!),
              ),
            ),
          Positioned(
            left: 20,
            top: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [_chip('● LIVE', live ? _red : const Color(0xFF6B5B48)), const SizedBox(width: 8), _chip(label, const Color(0xB3000000))]),
                if (status.isNotEmpty) ...[const SizedBox(height: 6), _chip(status, const Color(0x99000000))],
                if (_conn == 'failed')
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                    constraints: const BoxConstraints(maxWidth: 380),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('The live stopped. $_reason', style: const TextStyle(fontSize: 12.5, color: Brand.brownDark)),
                        ),
                        TextButton(
                          onPressed: () async {
                            try {
                              final url = await _svc.streamUrl(_s!, title: _title.text.trim());
                              setState(() => _conn = 'connecting');
                              await _engine.start(url, null);
                              _svc.status('live', title: _title.text.trim(), showOnSite: _showOnSite, notify: false, overlay: _overlay, portrait: _portrait).catchError((Object _) => false);
                            } catch (e) {
                              if (mounted) toast(context, '$e');
                            }
                          },
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            right: 18,
            top: 0,
            bottom: 0,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _roundAction('Lower\nthird', _showLower ? Brand.gold : const Color(0x66FFFFFF), () {
                  setState(() => _showLower = !_showLower);
                  _localChange();
                }, onLong: _editLowerThird),
                _roundAction('Edit', const Color(0x66FFFFFF), _editLowerThird),
                _roundAction(_muted ? 'Mic off' : 'Mic', _muted ? _red.withValues(alpha: 0.7) : const Color(0x66FFFFFF), () {
                  setState(() => _muted = !_muted);
                  _engine.mute(_muted);
                }),
                _roundAction('Flip', const Color(0x66FFFFFF), _engine.flip),
                _roundAction('End', _red, _end),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundAction(String label, Color color, VoidCallback onTap, {VoidCallback? onLong}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Material(
      color: color,
      shape: const CircleBorder(side: BorderSide(color: Color(0x80FFFFFF))),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        onLongPress: onLong,
        child: SizedBox(
          width: 58,
          height: 58,
          child: Center(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1.1),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _editLowerThird() async {
    final s = _s;
    if (s == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Brand.sand,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (c, set) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _lowerThirdCard(s),
                if (_serverOk && !s.pageMode)
                  FormSection(
                    title: 'Facebook link (optional)',
                    note: 'Paste the live\'s Facebook link so people can watch it inside our app.',
                    children: [
                      _input(_videoUrl, 'https://www.facebook.com/…/videos/…'),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () async {
                            final ok = await _svc
                                .status('live', title: _title.text.trim(), showOnSite: _showOnSite, notify: false, portrait: _portrait, videoUrl: _videoUrl.text.trim())
                                .catchError((Object _) => false);
                            if (c.mounted) toast(c, ok ? 'Link saved. The app can play the live now.' : 'The link could not be saved.');
                          },
                          child: const Text('Save link'),
                        ),
                      ),
                    ],
                  ),
                GoldButton(
                  'Show on the live',
                  onTap: () {
                    setState(() => _showLower = true);
                    Navigator.pop(c);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    _localChange();
  }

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
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
              child: Column(
                children: [
                  const Text(
                    'Jazakumullahu khairan',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Agency', fontSize: 34, color: Brand.brownDark, height: 1.05),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _title.text.trim(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Brand.muted),
                  ),
                  const SizedBox(height: 14),
                  Row(children: [_stat(fmtClock(_length), 'Length'), if (has) _stat(fmtSize(_bytes), 'Saved on phone')]),
                  if (has) ...[const SizedBox(height: 10), Text('${_recordHeight}p, with logo and lower third', style: const TextStyle(fontSize: 12.5, color: Brand.muted))],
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
                  style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder()),
                  onPressed: _moving ? null : _saveToWebsite,
                  child: Text(_opened ? 'Open the upload again' : 'Save to website', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _moving ? null : () => _keepOnPhone(),
                child: Text(
                  _moving ? 'Moving it to the Gallery…' : (_opened ? 'Done (move the recording to the Gallery)' : 'Not now (keep it on the phone)'),
                  style: const TextStyle(color: Brand.brown),
                ),
              ),
              if (_opened)
                TextButton(
                  onPressed: _moving ? null : _deleteRecording,
                  child: const Text('Delete it from this phone', style: TextStyle(color: _red)),
                ),
            ] else
              GoldButton('Done', onTap: () => Navigator.pop(context)),
          ],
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
      if (mounted) toast(context, e is AdminApiException ? e.message : '$e');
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
          note: 'Paste the persistent stream key from Facebook Live Producer once. Only Super Admins (and admins they allow) can go live. The key stays hidden.',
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
        FormSection(
          title: 'Logo on the picture',
          children: [
            Row(
              children: [
                Image.asset('assets/images/logo.png', height: 34),
                const Spacer(),
                const Text('Top right', style: TextStyle(color: Brand.muted)),
              ],
            ),
          ],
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

  final _title = TextEditingController();
  final _name = TextEditingController();
  final _topic = TextEditingController();
  String _lang = 'en';
  bool _showLower = false;
  bool _showLogo = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
    for (final c in [_title, _name, _topic]) {
      c.addListener(() {
        if (!_dirty) setState(() => _dirty = true);
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    for (final c in [_title, _name, _topic]) {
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
      if (mounted) setState(() => _error = '$e');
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
      if (mounted && _state == null) setState(() => _error = '$e');
    }
  }

  void _apply(Map<String, dynamic> st, {bool keepEdits = false}) {
    final o = LiveOverlay.from(st);
    setState(() {
      _state = st;
      _showLower = o.showLower;
      _showLogo = o.showLogo;
      if (!keepEdits) {
        _title.text = '${st['title'] ?? ''}';
        _name.text = o.name;
        _topic.text = o.topic;
        _lang = o.lang;
        _dirty = false;
      }
    });
    _renderPreview();
  }

  LiveOverlay get _overlay => LiveOverlay(showLogo: _showLogo, showLower: _showLower, name: _name.text, topic: _topic.text, lang: _lang);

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
      if (mounted) toast(context, e is AdminApiException ? e.message : '$e');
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
        else if (!live)
          const EmptyPanel('Nobody is live right now. This page updates by itself when a live starts.', icon: Icons.live_tv_outlined)
        else ...[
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
              _switch('Logo', _showLogo, (v) {
                setState(() => _showLogo = v);
                _send({
                  'logo': {'show': v},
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
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title (app and recording)'),
              ),
              const SizedBox(height: 14),
              GoldButton(
                'Update the live',
                busy: _busy,
                onTap: () => _send({
                  'title': _title.text.trim(),
                  'lowerThird': {'show': true, 'name': _name.text.trim(), 'topic': _topic.text.trim(), 'lang': _lang},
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
