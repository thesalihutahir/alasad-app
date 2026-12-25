import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../ui/theme.dart';
import '../video_upload.dart';
import 'kit.dart';

/// Cut the start and the end off a video before it goes to the website. Shows the first and the
/// last picture that will be kept. Returns (startMs, endMs), with 0 meaning "not cut", or null
/// when closed. The file on the phone is never changed.
Future<(int, int)?> showTrimSheet(BuildContext context, {required String path, required int durationMs, int startMs = 0, int endMs = 0}) {
  if (durationMs <= 2000) {
    toast(context, 'This video is too short to trim.');
    return Future.value(null);
  }
  return showAdminSheet<(int, int)>(context, (c) => _TrimSheet(path: path, durationMs: durationMs, startMs: startMs, endMs: endMs));
}

class _TrimSheet extends StatefulWidget {
  const _TrimSheet({required this.path, required this.durationMs, required this.startMs, required this.endMs});
  final String path;
  final int durationMs;
  final int startMs, endMs;
  @override
  State<_TrimSheet> createState() => _TrimSheetState();
}

class _TrimSheetState extends State<_TrimSheet> {
  late double _a = widget.startMs.toDouble();
  late double _b = (widget.endMs > 0 ? widget.endMs : widget.durationMs).toDouble();
  File? _first, _last;
  bool _loaded = false;
  int _ask = 0;

  double get _max => widget.durationMs.toDouble();
  static const _minLength = 1000.0;

  @override
  void initState() {
    super.initState();
    _frames();
  }

  Future<void> _frames() async {
    final ask = ++_ask;
    final dir = Directory('${(await getTemporaryDirectory()).path}/trim_frames');
    await dir.create(recursive: true);
    Future<File?> at(double ms, String tag) => VideoUploader.frameOf(widget.path, '${dir.path}/${tag}_${ms.round()}_${DateTime.now().microsecondsSinceEpoch}.jpg', atMs: ms.round(), maxSide: 480);
    final f = await at(_a, 'a');
    final l = await at((_b - 200).clamp(0, _max), 'b');
    if (!mounted || ask != _ask) return;
    setState(() {
      _first = f;
      _last = l;
      _loaded = true;
    });
  }

  void _nudge(bool start, double by) {
    HapticFeedback.selectionClick();
    setState(() {
      if (start) {
        _a = (_a + by).clamp(0, _b - _minLength);
      } else {
        _b = (_b + by).clamp(_a + _minLength, _max);
      }
    });
    _frames();
  }

  Widget _end(String label, double ms, File? pic, bool start) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Brand.muted),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(
              color: Brand.brownDark,
              child: pic != null
                  ? Image.file(pic, fit: BoxFit.contain, gaplessPlayback: true)
                  : Center(
                      child: _loaded
                          ? const Icon(Icons.movie_outlined, color: Brand.beige)
                          : const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Brand.gold)),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            _chip('−5 s', () => _nudge(start, -5000)),
            Expanded(
              child: Text(
                fmtDuration(ms / 1000),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.brownDark),
              ),
            ),
            _chip('+5 s', () => _nudge(start, 5000)),
          ],
        ),
      ],
    ),
  );

  Widget _chip(String t, VoidCallback onTap) => InkWell(
    borderRadius: BorderRadius.circular(10),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Brand.line),
      ),
      child: Text(
        t,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.brown),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cutStart = _a > 0;
    final cutEnd = _b < _max - 500;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Trim the video',
            style: TextStyle(fontFamily: 'Agency', fontSize: 26, color: Brand.brownDark),
          ),
          const SizedBox(height: 2),
          const Text('Cut the start or the end. Only the website copy is shorter; the video on this phone stays whole.', style: TextStyle(fontSize: 13, color: Brand.muted)),
          const SizedBox(height: 14),
          Row(children: [_end('Starts with', _a, _first, true), const SizedBox(width: 12), _end('Ends with', _b, _last, false)]),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(activeTrackColor: Brand.gold, inactiveTrackColor: Brand.line, thumbColor: Brand.gold, overlayColor: Brand.gold.withValues(alpha: 0.15)),
            child: RangeSlider(
              min: 0,
              max: _max,
              values: RangeValues(_a, _b),
              onChanged: (v) {
                if (v.end - v.start < _minLength) return;
                setState(() {
                  _a = v.start;
                  _b = v.end;
                });
              },
              onChangeEnd: (_) => _frames(),
            ),
          ),
          Text(
            'New length ${fmtDuration((_b - _a) / 1000)} of ${fmtDuration(_max / 1000)}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: Brand.muted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (widget.startMs > 0 || widget.endMs > 0) Expanded(child: GoldButton('Keep it whole', outline: true, onTap: () => Navigator.pop(context, (0, 0)))),
              if (widget.startMs > 0 || widget.endMs > 0) const SizedBox(width: 10),
              Expanded(
                child: GoldButton('Done', icon: Icons.content_cut_rounded, onTap: () => Navigator.pop(context, (cutStart ? _a.round() : 0, cutEnd ? _b.round() : 0))),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
