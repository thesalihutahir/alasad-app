import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../../ui/widgets/aef_video_player.dart';
import '../api.dart';
import '../uploads.dart';
import '../video_upload.dart';
import 'imprint_view.dart';
import 'trim_sheet.dart';
import 'kit.dart';
import 'scope.dart';
import '../errors.dart';

/// The "Video file" box of the Videos and Podcasts editors, like the website's
/// VideoFileField: choose a video, it is made smaller on the phone and uploaded
/// straight away; the item stores the result in `videoFile`.
class VideoFileField extends StatefulWidget {
  const VideoFileField({
    super.key,
    required this.value,
    required this.thumbnail,
    required this.onChange,
    required this.onCover,
    required this.onBusy,
    this.enabled = true,
    this.autoCoverToken = 0,
    this.initialVideo,
    this.initialQuality,
  });

  final Map<String, dynamic>? value;
  final String thumbnail;
  final ValueChanged<Map<String, dynamic>?> onChange;

  /// Changes when the form wants a cover made from the video again.
  final int autoCoverToken;

  /// A new cover link; [automatic] is true for the picture taken from the video.
  final void Function(String url, bool automatic) onCover;

  /// True while a video or a cover is being prepared or uploaded (saving waits).
  final ValueChanged<bool> onBusy;
  final bool enabled;

  /// A video to upload as soon as the form opens (the recording of a live), at this quality.
  final ChosenVideo? initialVideo;
  final VideoQuality? initialQuality;

  @override
  State<VideoFileField> createState() => _VideoFileFieldState();
}

class _VideoFileFieldState extends State<VideoFileField> with AutomaticKeepAliveClientMixin {
  // The form is a scrolling list that lets go of what is off screen. Without this, scrolling the
  // video card away stopped its upload, and scrolling back started it again from the beginning
  // (the crash after a live: the phone's video encoder was started and stopped over and over).
  @override
  bool get wantKeepAlive => true;

  // The recording of a live is started once only, whatever happens to this card.
  static final Set<String> _startedOnce = {};

  String _quality = 'small';
  String _stage = ''; // '', prepare, upload
  double _progress = 0;
  bool _waiting = false;
  bool _coverBusy = false;
  String _name = '';
  String _saved = '';
  VideoCancel? _cancel;

  // A chosen video waiting for "Upload video": seen first from the phone, with the imprint switch.
  ChosenVideo? _chosen;
  int _cw = 0, _chh = 0, _cms = 0;
  bool _imprint = false;
  bool _addingImprint = false;

  bool get _busy => _stage.isNotEmpty || _coverBusy;

  void _setBusy() => widget.onBusy(_busy);

  @override
  void dispose() {
    if (_stage.isNotEmpty) {
      _cancel?.cancel();
      VideoUploader.release();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final v = widget.initialVideo;
    if (v != null && _startedOnce.add('${v.key}|${identityHashCode(widget.initialVideo)}')) {
      if (widget.initialQuality != null && videoQualities.any((q) => q.id == widget.initialQuality!.id)) _quality = widget.initialQuality!.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startUpload(v, widget.initialQuality);
      });
    }
  }

  /// Choosing a video shows it first, here on the phone; the upload starts with "Upload video",
  /// once the imprint and the size are chosen (as on the website).
  Future<void> _choose() async {
    ChosenVideo? chosen;
    try {
      chosen = await VideoUploader.pick();
    } catch (e) {
      if (mounted) toast(context, 'Could not open the file: ${plainError(e)}');
      return;
    }
    if (chosen == null || !mounted) return;
    if (chosen.web != null) {
      // Browser version: shown by name; it goes as it is.
      HapticFeedback.selectionClick();
      setState(() {
        _chosen = chosen;
        _cw = _chh = _cms = 0;
        _imprint = false;
      });
      return;
    }
    final probe = await VideoUploader.probeFile(chosen.file.path);
    if (!mounted) return;
    if (probe == null || '${probe['videoMime'] ?? ''}'.isEmpty) {
      toast(context, 'That file could not be opened as a video. Please choose another file.');
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _chosen = chosen;
      _cw = (probe['width'] as num?)?.toInt() ?? 0;
      _chh = (probe['height'] as num?)?.toInt() ?? 0;
      _cms = (probe['durationMs'] as num?)?.toInt() ?? 0;
      _imprint = false; // off each time (owner: optional)
    });
  }

  Future<void> _startUpload(ChosenVideo chosen, VideoQuality? forced, {bool imprint = false}) async {
    final data = AdminScope.read(context);
    if (chosen.size <= 0) {
      toast(context, 'That file is empty.');
      return;
    }
    final quality = forced ?? videoQualities.firstWhere((q) => q.id == _quality);
    final uploader = VideoUploader(data.api);
    final cancel = _cancel = VideoCancel();
    _addingImprint = imprint && !chosen.imprinted;
    setState(() {
      _name = chosen.name;
      _stage = 'prepare';
      _progress = 0;
      _waiting = false;
      _saved = '';
    });
    _setBusy();
    HapticFeedback.selectionClick();
    var lastShown = -1;
    void notify() {
      final pct = (_progress * 100).floor();
      if (pct == lastShown) return;
      lastShown = pct;
      VideoUploader.keepAlive(
        _stage == 'prepare' ? (_addingImprint ? 'Adding the imprint' : 'Making the video smaller') : 'Uploading video',
        _waiting ? 'Waiting for your connection' : '$_name · $pct%',
        pct,
      );
    }

    notify();
    try {
      final result = await uploader.run(
        chosen,
        quality,
        cancel: cancel,
        imprint: imprint,
        onStage: (s) {
          if (!mounted) return;
          setState(() {
            _stage = s;
            _progress = 0;
          });
          lastShown = -1;
          notify();
        },
        onProgress: (p) {
          if (!mounted) return;
          setState(() => _progress = p);
          notify();
        },
        onWaiting: (w) {
          if (!mounted || w == _waiting) return;
          setState(() => _waiting = w);
          lastShown = -1;
          notify();
        },
        askOriginal: (bytes) async {
          if (!mounted) return false;
          return confirm(
            context,
            title: 'Upload the video as it is?',
            message: 'This phone could not make the video smaller, so it would be uploaded as it is: ${fmtSize(bytes)}. That uses more storage and data.',
            action: 'Upload',
          );
        },
      );
      if (!mounted) return;
      widget.onChange(result.file);
      final saving = result.before > result.after ? ' (was ${fmtSize(result.before)})' : '';
      setState(() {
        _stage = '';
        _saved = saving;
        _chosen = null;
      });
      _setBusy();
      HapticFeedback.mediumImpact();
      // The video is attached first; the cover follows and never holds it up.
      if (result.cover != null) unawaited(_uploadCover(result.cover!, automatic: true));
    } on VideoCancelled {
      await uploader.discard();
      if (mounted) setState(() => _stage = '');
      _setBusy();
    } catch (e) {
      if (mounted) {
        setState(() => _stage = '');
        _setBusy();
        toast(context, e is VideoUploadError || e is AdminApiException ? plainError(e) : 'The video could not be uploaded: ${plainError(e)}');
      }
    } finally {
      await VideoUploader.release();
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  Future<void> _uploadCover(File file, {required bool automatic, PickedFile? picked}) async {
    final data = AdminScope.read(context);
    setState(() => _coverBusy = true);
    _setBusy();
    try {
      final f = picked ?? PickedFile(name: 'cover.jpg', file: file, size: await file.length(), mime: 'image/jpeg');
      final url = await data.uploads.upload(f, 'video_thumbnails');
      widget.onCover(url, automatic);
    } catch (e) {
      if (mounted && !automatic) toast(context, plainError(e));
    } finally {
      if (mounted) setState(() => _coverBusy = false);
      _setBusy();
    }
  }

  Future<void> _start() async {
    final chosen = _chosen;
    if (chosen == null) return;
    // On mobile data, say so first: a lecture is hundreds of megabytes.
    try {
      final c = await Connectivity().checkConnectivity();
      if (!c.contains(ConnectivityResult.wifi) && !c.contains(ConnectivityResult.ethernet) && c.contains(ConnectivityResult.mobile) && mounted) {
        final q = videoQualities.firstWhere((q) => q.id == _quality);
        final ok = await confirm(context, title: 'You are on mobile data', message: 'Videos are large (${q.note.split(', ').last}). Upload over mobile data anyway?', action: 'Continue');
        if (!ok) return;
      }
    } catch (_) {}
    if (!mounted) return;
    await _startUpload(chosen, null, imprint: _imprint);
  }

  Future<void> _remove() async {
    final ok = await confirm(context, title: 'Remove this video?', message: 'The item will use its YouTube link again, if it has one.', action: 'Remove', danger: true);
    if (!ok) return;
    widget.onChange(null);
    await VideoUploader.clearRecord();
    if (mounted) setState(() => _saved = '');
  }

  /// A short-lived address for watching the uploaded file in our own player (as on the website).
  String? _previewKey;
  String? _previewUrl;
  String? _previewError;

  Future<void> _loadPreview(String key) async {
    _previewKey = key;
    _previewUrl = null;
    _previewError = null;
    try {
      final url = await VideoUploader(AdminScope.read(context).api).previewUrl(key);
      if (mounted && _previewKey == key) setState(() => _previewUrl = url);
    } catch (e) {
      if (mounted && _previewKey == key) setState(() => _previewError = plainError(e));
    }
  }

  Widget _preview(Map<String, dynamic> v) {
    final key = '${v['key']}';
    if (_previewKey != key) WidgetsBinding.instance.addPostFrameCallback((_) => _loadPreview(key));
    final w = (v['width'] as num?)?.toDouble() ?? 16;
    final h = (v['height'] as num?)?.toDouble() ?? 9;
    final ratio = w > 0 && h > 0 ? (w / h).clamp(9 / 16, 16 / 9) : 16 / 9;
    if (_previewUrl == null || _previewUrl!.isEmpty) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(18)),
          alignment: Alignment.center,
          child: _previewError != null
              ? TextButton(
                  onPressed: () => _loadPreview(key),
                  child: const Text('Could not load the video. Try again', style: TextStyle(color: Colors.white)),
                )
              : const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Brand.gold)),
        ),
      );
    }
    return AefVideoPlayer(
      key: ValueKey(key),
      url: _previewUrl!,
      mediaKey: '/api/video/admin/$key',
      title: 'Preview',
      poster: widget.thumbnail.isEmpty ? null : widget.thumbnail,
      aspectRatio: ratio.toDouble(),
      compact: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final v = widget.value;
    final empty = _stage.isEmpty;
    return Container(
      padding: empty ? EdgeInsets.zero : const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: empty ? null : BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(16)),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        child: _stage.isNotEmpty ? _working() : (v != null && '${v['key'] ?? ''}'.isNotEmpty ? _done(v) : _empty()),
      ),
    );
  }

  Widget _empty() {
    if (_chosen != null) return _chosenView(_chosen!);
    return DropArea(
      icon: Icons.movie_outlined,
      title: 'Choose a video',
      note: 'You see it here first. It is then made smaller on this phone and uploaded, and keeps going if you lock the phone.',
      onTap: widget.enabled ? _choose : null,
    );
  }

  Widget _chosenView(ChosenVideo c) {
    final w = _cw > 0 ? _cw : 16, h = _chh > 0 ? _chh : 9;
    final ratio = (w / h).clamp(9 / 16, 16 / 9).toDouble();
    final facts = [if (_cms > 0) fmtDuration(_cms / 1000), fmtSize(c.size), if (_cw > 0 && _chh > 0) '${_cw < _chh ? _cw : _chh}p'].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (c.web != null)
          const EmptyPanel('Ready to upload as it is. Making it smaller, trimming and the imprint are done in the Android app.', icon: Icons.movie_outlined)
        else
          AefVideoPlayer(
            key: ValueKey(c.file.path),
            url: '',
            localPath: c.file.path,
            mediaKey: 'local:${c.file.path}',
            title: c.name,
            aspectRatio: ratio,
            compact: true,
            overlay: ImprintOverlay(videoWidth: w, videoHeight: h, visible: _imprint),
          ),
        const SizedBox(height: 8),
        Text(
          c.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
        ),
        Text(facts, style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
        const SizedBox(height: 10),
        if (c.web == null) ...[_trimRow(c), const SizedBox(height: 10)],
        Container(
          padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Brand.line),
          ),
          child: c.web != null
              ? const SizedBox(height: 4)
              : c.imprinted
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.verified_outlined, size: 18, color: Brand.gold),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'This recording already has the imprint',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                        ),
                      ),
                    ],
                  ),
                )
              : SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _imprint,
                  activeThumbColor: Colors.white,
                  activeTrackColor: Brand.gold,
                  onChanged: widget.enabled
                      ? (v) {
                          HapticFeedback.selectionClick();
                          setState(() => _imprint = v);
                        }
                      : null,
                  title: const Text(
                    "Add the foundation's imprint",
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                  ),
                  subtitle: Text(
                    _imprint ? 'It becomes part of the video, also when people download it.' : 'Leave this off if the video already has it, such as a recording from the app.',
                    style: const TextStyle(fontSize: 11.5, color: Brand.muted),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        if (c.web == null) ..._qualityList(),
        const SizedBox(height: 4),
        Row(
          children: [
            TextButton(
              onPressed: widget.enabled ? _choose : null,
              child: const Text(
                'Change',
                style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700),
              ),
            ),
            const Spacer(),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Brand.brownDark, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
              onPressed: widget.enabled ? _start : null,
              icon: const Icon(Icons.cloud_upload_outlined, size: 18),
              label: const Text('Upload video', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ],
    );
  }

  /// Trim: cut the start or end off the website copy before upload.
  Widget _trimRow(ChosenVideo c) {
    final cut = c.trimmed;
    final end = c.endMs > 0 ? c.endMs : _cms;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: !widget.enabled || _cms <= 0
            ? null
            : () async {
                final r = await showTrimSheet(context, path: c.file.path, durationMs: _cms, startMs: c.startMs, endMs: c.endMs);
                if (r == null || !mounted) return;
                setState(() => _chosen = c.trim(r.$1, r.$2));
              },
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cut ? Brand.gold : Brand.line),
          ),
          child: Row(
            children: [
              Icon(Icons.content_cut_rounded, size: 18, color: cut ? Brand.gold : Brand.brown),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cut ? 'Trimmed: ${fmtDuration(c.startMs / 1000)} to ${fmtDuration(end / 1000)}' : 'Trim the start or end',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                    ),
                    Text(
                      cut ? 'New length ${fmtDuration((end - c.startMs) / 1000)}. The video on this phone stays whole.' : 'Optional. Cut waiting time before or after the programme.',
                      style: const TextStyle(fontSize: 11.5, color: Brand.muted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Brand.brown),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _qualityList() {
    return [
      for (final q in videoQualities)
        GestureDetector(
          onTap: widget.enabled
              ? () {
                  HapticFeedback.selectionClick();
                  setState(() => _quality = q.id);
                }
              : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            decoration: BoxDecoration(
              color: _quality == q.id ? const Color(0xFFFDF3E4) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _quality == q.id ? Brand.gold : Brand.line, width: _quality == q.id ? 1.5 : 1),
            ),
            child: Row(
              children: [
                Icon(_quality == q.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 18, color: _quality == q.id ? Brand.gold : const Color(0xFFC9BBA6)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        q.label,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                      ),
                      Text(q.note, style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _working() {
    final pct = (_progress * 100).clamp(0, 100).round();
    final label = _stage == 'prepare' ? (_addingImprint ? 'Adding the imprint' : 'Making the video smaller') : (_waiting ? 'Waiting for your connection' : 'Uploading $pct%');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconBubble(_stage == 'prepare' ? Icons.compress_rounded : Icons.cloud_upload_outlined, dark: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark),
                  ),
                  Text(
                    _stage == 'prepare' ? '$_name · $pct%' : _name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: Brand.muted),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _cancel?.cancel(),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Color(0xFFB54A2A), fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: _waiting ? null : _progress, minHeight: 6, color: Brand.gold, backgroundColor: Brand.sand),
        ),
        const SizedBox(height: 6),
        const Text('Keeps going if you lock the phone or switch apps. Keep this screen open until it finishes.', style: TextStyle(fontSize: 11, color: Brand.muted)),
      ],
    );
  }

  /// An uploaded video with no cover yet (for example from an older upload): make one from the video,
  /// as the website does. Runs once per video.
  String? _autoCoverFor;
  int _autoToken = 0;
  void _maybeAutoCover(Map<String, dynamic> v) {
    final key = '${v['key'] ?? ''}';
    if (widget.autoCoverToken != _autoToken) {
      _autoToken = widget.autoCoverToken;
      _autoCoverFor = null;
    }
    if (!widget.enabled || key.isEmpty || widget.thumbnail.isNotEmpty || _coverBusy || _autoCoverFor == key) return;
    _autoCoverFor = key;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final api = AdminScope.read(context).api;
      setState(() => _coverBusy = true);
      _setBusy();
      try {
        final file = await VideoUploader(api).coverFromUpload(key, (v['duration'] as num?) ?? 0);
        if (!mounted) return;
        setState(() => _coverBusy = false);
        await _uploadCover(file, automatic: true);
      } catch (_) {
        // No cover is not an error: the admin can still choose one.
        if (mounted) setState(() => _coverBusy = false);
        _setBusy();
      }
    });
  }

  Widget _done(Map<String, dynamic> v) {
    _maybeAutoCover(v);
    final h = (v['height'] as num?)?.toInt() ?? 0;
    final w = (v['width'] as num?)?.toInt() ?? 0;
    final p = w > 0 && h > 0 ? (w < h ? w : h) : 0;
    final facts = [
      if ((v['duration'] as num? ?? 0) > 0) fmtDuration(v['duration'] as num),
      if ((v['size'] as num? ?? 0) > 0) fmtSize(v['size'] as num) + _saved,
      if (p > 0) '${p}p',
      if (v['imprint'] == true) 'with the imprint',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _preview(v),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: const Icon(Icons.check_circle_outline_rounded, size: 20, color: Brand.gold),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Video uploaded',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark),
                    ),
                    Text(facts, style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
                  ],
                ),
              ),
              if (widget.enabled)
                TextButton.icon(
                  style: TextButton.styleFrom(backgroundColor: Colors.white, shape: const StadiumBorder()),
                  onPressed: _coverBusy ? null : _remove,
                  icon: const Icon(Icons.close_rounded, size: 16, color: Brand.brownDark),
                  label: const Text(
                    'Remove',
                    style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
