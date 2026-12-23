import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../ui/theme.dart';
import '../api.dart';
import '../live.dart';
import '../errors.dart';

/// "Watch the test": during a private test Facebook hides the live from everyone, the Page included.
/// This asks the website every 5 seconds whether Facebook is receiving the picture, and plays
/// Facebook's admin-only preview (DASH) on this phone. The preview address is never shown.
class LiveTestPreview extends StatefulWidget {
  const LiveTestPreview({super.key, required this.service, this.play = true, this.phone});
  final LiveService service;

  /// On the streaming phone: what the phone's own connection to Facebook says (connected, last error).
  final ValueListenable<String>? phone;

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
  String? _checkError;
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
        _checkError = null;
      });
      if (_watch) await _ensurePlayer();
    } catch (e) {
      // Keep the last answer, but say why this check failed; the next check tries again.
      if (mounted) setState(() => _checkError = e is AdminApiException ? e.message : plainError(e));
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

  static const _stages = {
    'created': 'Facebook has the test ready, waiting for the phone',
    'waiting_for_picture': 'Waiting for the picture to reach Facebook',
    'receiving': 'Facebook is receiving the picture',
    'facebook_error': 'Facebook reports a problem',
  };

  /// What the website and Facebook say, so a failed test shows why.
  List<Widget> _details(Map<String, dynamic>? p) {
    const small = TextStyle(fontSize: 12.5, color: Brand.brownDark, height: 1.4);
    const warn = TextStyle(fontSize: 12.5, color: Color(0xFFB3261E), height: 1.4, fontWeight: FontWeight.w700);
    final out = <Widget>[];
    void line(String t, {bool bad = false}) => out.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Text(t, style: bad ? warn : small),
      ),
    );
    if (widget.phone != null) {
      out.add(
        ValueListenableBuilder<String>(
          valueListenable: widget.phone!,
          builder: (_, v, _) => Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text('This phone: $v', style: small),
          ),
        ),
      );
    }
    if (_checkError != null) line('Could not ask the website: $_checkError', bad: true);
    if (p == null) return out;
    if (p['notFound'] == true) {
      line('Website: ${p['message'] ?? 'no private test is on air.'}', bad: true);
      return out;
    }
    final stage = '${p['stage'] ?? ''}';
    if (stage.isNotEmpty) line('Facebook: ${_stages[stage] ?? stage}', bad: stage == 'facebook_error');
    final facts = [
      if (p['status'] != null) 'status ${p['status']}',
      if (p['ingestCount'] != null) 'streams in ${p['ingestCount']}',
      if (p['fps'] != null) '${p['fps']} fps',
      if (p['ageSeconds'] != null) 'started ${p['ageSeconds']} s ago',
      if (p['appSaidLive'] != null) p['appSaidLive'] == true ? 'app reported live' : 'app has not reported live',
    ];
    if (facts.isNotEmpty) line(facts.join(' · '));
    if ('${p['statusError'] ?? ''}'.isNotEmpty) line('The website refused the phone\'s "live" report: ${p['statusError']}', bad: true);
    if (p['appSaidLive'] == false) line('The phone has not told the website it is live yet.', bad: true);
    if (p['addressMatches'] == false) line('The stream address does not match this Facebook live. Stop and start the test again.', bad: true);
    if ('${p['facebookError'] ?? ''}'.isNotEmpty) line('Facebook error: ${p['facebookError']}', bad: true);
    for (final m in (p['messages'] as List? ?? const [])) {
      if (m is Map) line('Facebook ${m['type'] ?? 'note'}: ${m['message'] ?? ''}${m['code'] != null ? ' (${m['code']})' : ''}', bad: '${m['type']}'.toLowerCase().contains('error'));
    }
    if (p['partial'] == true) line('Facebook answered only in part; some details may be missing.');
    return out;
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
                p == null ? 'Checking…' : (p['notFound'] == true ? 'No test found' : (receiving ? 'Facebook is receiving the picture' : 'Not receiving yet')),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ..._details(p),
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
