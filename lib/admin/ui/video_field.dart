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
import 'kit.dart';
import 'scope.dart';

/// The "Video file" box of the Videos and Podcasts editors, like the website's
/// VideoFileField: choose a video, it is made smaller on the phone and uploaded
/// straight away; the item stores the result in `videoFile`.
class VideoFileField extends StatefulWidget {
  const VideoFileField({super.key, required this.value, required this.thumbnail, required this.onChange, required this.onCover, required this.onBusy, this.enabled = true});

  final Map<String, dynamic>? value;
  final String thumbnail;
  final ValueChanged<Map<String, dynamic>?> onChange;

  /// A new cover link; [automatic] is true for the picture taken from the video.
  final void Function(String url, bool automatic) onCover;

  /// True while a video or a cover is being prepared or uploaded (saving waits).
  final ValueChanged<bool> onBusy;
  final bool enabled;

  @override
  State<VideoFileField> createState() => _VideoFileFieldState();
}

class _VideoFileFieldState extends State<VideoFileField> {
  String _quality = 'small';
  String _stage = ''; // '', prepare, upload
  double _progress = 0;
  bool _waiting = false;
  bool _coverBusy = false;
  String _name = '';
  String _saved = '';
  VideoCancel? _cancel;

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

  Future<void> _choose() async {
    final data = AdminScope.read(context);
    ChosenVideo? chosen;
    try {
      chosen = await VideoUploader.pick();
    } catch (e) {
      if (mounted) toast(context, 'Could not open the file: $e');
      return;
    }
    if (chosen == null || !mounted) return;
    if (chosen.size <= 0) {
      toast(context, 'That file is empty.');
      return;
    }
    final quality = videoQualities.firstWhere((q) => q.id == _quality);
    final uploader = VideoUploader(data.api);
    final cancel = _cancel = VideoCancel();
    setState(() {
      _name = chosen!.name;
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
      VideoUploader.keepAlive(_stage == 'prepare' ? 'Making the video smaller' : 'Uploading video', _waiting ? 'Waiting for your connection' : '$_name · $pct%', pct);
    }

    notify();
    try {
      final result = await uploader.run(
        chosen,
        quality,
        cancel: cancel,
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
        toast(context, e is VideoUploadError || e is AdminApiException ? '$e' : 'The video could not be uploaded: $e');
      }
    } finally {
      await VideoUploader.release();
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  Future<void> _pickCover() async {
    try {
      final files = await Uploads.pick(PickKind.image);
      if (files.isEmpty || !mounted) return;
      await _uploadCover(files.first.file, automatic: false, picked: files.first);
    } on UploadException catch (e) {
      if (mounted) toast(context, e.message);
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
      if (mounted && !automatic) toast(context, '$e');
    } finally {
      if (mounted) setState(() => _coverBusy = false);
      _setBusy();
    }
  }

  Future<void> _start() async {
    // On mobile data, say so first: a lecture is hundreds of megabytes.
    try {
      final c = await Connectivity().checkConnectivity();
      if (!c.contains(ConnectivityResult.wifi) && !c.contains(ConnectivityResult.ethernet) && c.contains(ConnectivityResult.mobile) && mounted) {
        final q = videoQualities.firstWhere((q) => q.id == _quality);
        final ok = await confirm(context, title: 'You are on mobile data', message: 'Videos are large (${q.note.split(', ').last}). Upload over mobile data anyway?', action: 'Continue');
        if (!ok) return;
      }
    } catch (_) {}
    await _choose();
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
      if (mounted && _previewKey == key) setState(() => _previewError = '$e');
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
    final v = widget.value;
    final empty = _stage.isEmpty && !(v != null && '${v['key'] ?? ''}'.isNotEmpty);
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
        const SizedBox(height: 4),
        DropArea(
          icon: Icons.movie_outlined,
          title: 'Choose a video',
          note: 'It is made smaller on this phone, then uploaded. It keeps going if you lock the phone.',
          onTap: widget.enabled ? _start : null,
        ),
      ],
    );
  }

  Widget _working() {
    final pct = (_progress * 100).clamp(0, 100).round();
    final label = _stage == 'prepare' ? 'Making the video smaller' : (_waiting ? 'Waiting for your connection' : 'Uploading $pct%');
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

  Widget _done(Map<String, dynamic> v) {
    final h = (v['height'] as num?)?.toInt() ?? 0;
    final w = (v['width'] as num?)?.toInt() ?? 0;
    final p = w > 0 && h > 0 ? (w < h ? w : h) : 0;
    final facts = [if ((v['duration'] as num? ?? 0) > 0) fmtDuration(v['duration'] as num), if ((v['size'] as num? ?? 0) > 0) fmtSize(v['size'] as num) + _saved, if (p > 0) '${p}p'].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _preview(v),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 84,
              height: 56,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ThumbImage(widget.thumbnail.isEmpty ? null : widget.thumbnail, size: 84, icon: Icons.smart_display_outlined),
                    if (_coverBusy)
                      const ColoredBox(
                        color: Color(0x66000000),
                        child: Center(
                          child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF3E8E5A)),
                      SizedBox(width: 5),
                      Text(
                        'Video uploaded',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(facts, style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (widget.enabled) _action(Icons.image_outlined, 'Cover', _coverBusy ? null : _pickCover),
            if (widget.enabled) _action(Icons.delete_outline_rounded, 'Remove', _coverBusy ? null : _remove, danger: true),
          ],
        ),
      ],
    );
  }

  Widget _action(IconData icon, String label, VoidCallback? onTap, {bool danger = false}) {
    final c = danger ? const Color(0xFFB54A2A) : Brand.gold;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: danger ? const Color(0xFFFBEDE8) : Brand.sand,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 17, color: c),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
