import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../ui/theme.dart';
import '../../ui/widgets/aef_video_player.dart';
import '../live.dart';
import '../recordings.dart';
import '../schema.dart';
import '../video_upload.dart';
import 'editor_screen.dart';
import 'kit.dart';
import 'trim_sheet.dart';
import '../errors.dart';

const _red = Color(0xFFD93A2B);

/// The three sizes a recording can go to the website in (the same choice as after a live), and
/// an optional trim of the start and end. Returns (quality, startMs, endMs), 0 = not cut.
Future<(VideoQuality, int, int)?> pickRecordingQuality(BuildContext context, Recording r) {
  var start = 0, end = 0;
  return showModalBottomSheet<(VideoQuality, int, int)>(
    context: context,
    backgroundColor: Brand.sand,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final total = r.lengthMs;
        final kept = (end > 0 ? end : total) - start;
        final mins = (start > 0 || end > 0 ? kept : total) / 60000;
        String est(int bitrate) => mins <= 0 ? '' : ' · about ${fmtSize((bitrate + videoAudioBitrate) / 8 * mins * 60)}';
        final cut = start > 0 || end > 0;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Save to website',
                  style: TextStyle(fontFamily: 'Agency', fontSize: 26, color: Brand.brownDark),
                ),
                const SizedBox(height: 4),
                const Text('Choose the size. You choose the playlist and the notification on the next page.', style: TextStyle(fontSize: 13, color: Brand.muted)),
                const SizedBox(height: 12),
                Card(
                  color: Colors.white,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: cut ? Brand.gold : Colors.transparent),
                  ),
                  child: ListTile(
                    leading: Icon(Icons.content_cut_rounded, color: cut ? Brand.gold : Brand.brown),
                    title: Text(
                      cut ? 'Trimmed to ${fmtDuration(kept / 1000)}' : 'Trim the start or end first',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
                    ),
                    subtitle: Text(
                      cut
                          ? 'From ${fmtDuration(start / 1000)} to ${fmtDuration((end > 0 ? end : total) / 1000)}. The recording on this phone stays whole.'
                          : 'Optional. Cut waiting time before or after the programme.',
                      style: const TextStyle(fontSize: 12.5, color: Brand.muted),
                    ),
                    onTap: () async {
                      final t = await showTrimSheet(c, path: r.file.path, durationMs: total, startMs: start, endMs: end);
                      if (t != null) set(() => (start, end) = t);
                    },
                  ),
                ),
                for (final q in [...videoQualities, originalQuality])
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    child: ListTile(
                      title: Text(
                        q.label,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
                      ),
                      subtitle: Text(
                        q.side == 0 ? '${r.height > 0 ? '${r.height}p · ' : ''}${cut ? 'shorter copy' : fmtSize(r.bytes)} · for special recordings' : '${q.side}p${est(q.bitrate)}',
                        style: const TextStyle(fontSize: 12.5, color: Brand.muted),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, color: Brand.brown),
                      onTap: () => Navigator.pop(c, (q, start, end)),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Opens the new-video form with the recording attached; marks it "on the website" once saved.
Future<void> uploadRecording(BuildContext context, Recording r, VideoQuality q, {int startMs = 0, int endMs = 0}) async {
  File file;
  try {
    file = await Recordings.readable(r);
  } catch (e) {
    if (context.mounted) toast(context, 'The recording is no longer on this phone.');
    return;
  }
  if (!context.mounted) return;
  final t = r.at;
  String two(int n) => n.toString().padLeft(2, '0');
  final saved = await pushFull<bool>(
    context,
    EditorScreen(
      def: collections['videos']!,
      preset: EditorPreset(
        values: {'title': r.title, 'date': '${t.year}-${two(t.month)}-${two(t.day)}', 'category': r.lang == 'ar' ? 'Arabic' : (r.lang == 'ha' ? 'Hausa' : 'English')},
        video: ChosenVideo(file, r.name, r.bytes, imprinted: r.imprinted, startMs: startMs, endMs: endMs),
        quality: q,
      ),
    ),
  );
  if (saved == true) await r.update({'website': true});
}

/// Every live and offline recording kept on this phone: save to the website or the Gallery later.
class RecordingsScreen extends StatefulWidget {
  const RecordingsScreen({super.key});

  @override
  State<RecordingsScreen> createState() => _RecordingsScreenState();
}

class _RecordingsScreenState extends State<RecordingsScreen> {
  List<Recording>? _items;
  String? _error;

  /// The recording playing in its card (one at a time).
  String? _playing;
  static final Map<String, Future<File?>> _thumbs = {};

  Future<File?> _thumb(Recording r) => _thumbs.putIfAbsent(r.file.path, () async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/recording_thumbs');
    await dir.create(recursive: true);
    final out = File('${dir.path}/${r.name}.jpg');
    if (await out.exists() && await out.length() > 0) return out;
    final at = r.lengthMs > 0 ? (r.lengthMs * 0.1).round().clamp(0, 60000) : 2000;
    return VideoUploader.frameOf(r.file.path, out.path, atMs: at, maxSide: 720);
  });

  void _play(Recording r) {
    if (!r.file.existsSync()) {
      toast(context, 'The video is no longer on this phone.');
      return;
    }
    setState(() => _playing = r.file.path);
  }

  Widget _player(Recording r) {
    // Same shape rule as the player (and the website): portrait gets a narrower, centred frame.
    final ratio = r.portrait ? 9 / 16 : 16 / 9;
    if (_playing == r.file.path) {
      return AefVideoPlayer(key: ValueKey('rec:${r.file.path}'), url: '', localPath: r.file.path, mediaKey: 'recording:${r.name}', title: r.title, aspectRatio: ratio, compact: true);
    }
    final thumb = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: ratio,
        child: Material(
          color: Brand.brownDark,
          child: InkWell(
            onTap: () => _play(r),
            child: Stack(
              fit: StackFit.expand,
              children: [
                FutureBuilder<File?>(
                  future: _thumb(r),
                  builder: (c, snap) => snap.data == null ? const SizedBox() : Image.file(snap.data!, fit: BoxFit.contain),
                ),
                Center(
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), shape: BoxShape.circle),
                    child: const Icon(Icons.play_arrow_rounded, size: 34, color: Brand.brownDark),
                  ),
                ),
                if (r.lengthMs > 0)
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        fmtClock(Duration(milliseconds: r.lengthMs)),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ratio >= 1.2) return thumb;
    return LayoutBuilder(
      builder: (context, box) => Center(
        child: SizedBox(width: math.min(box.maxWidth, math.max(320.0, MediaQuery.sizeOf(context).height * 0.68 * ratio)), child: thumb),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await Recordings.list();
      if (!mounted) return;
      setState(() => _items = items);
      // Anything not in the Gallery yet goes there now (a recording is never kept in one place only).
      for (final r in items) {
        if (r.local.existsSync() && r.local.path != Recordings.active) unawaited(_gallery(r, quiet: true));
      }
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    }
  }

  Future<void> _gallery(Recording r, {bool quiet = false}) async {
    setState(() {});
    try {
      final where = await Recordings.toGallery(r);
      if (mounted && !quiet) toast(context, 'Saved in $where');
    } catch (e) {
      if (mounted) toast(context, 'Could not copy it to the Gallery: ${plainError(e)}');
    }
    if (mounted) setState(() {});
  }

  Future<void> _website(Recording r) async {
    final pick = await pickRecordingQuality(context, r);
    if (pick == null || !mounted) return;
    await uploadRecording(context, r, pick.$1, startMs: pick.$2, endMs: pick.$3);
    if (mounted) setState(() {});
  }

  Future<void> _delete(Recording r) async {
    final ok = await confirm(
      context,
      title: 'Remove it from this list?',
      message: 'The video stays in ${r.gallery}. Delete it from the Gallery yourself when you no longer need it.',
      action: 'Remove',
      danger: true,
    );
    if (!ok) return;
    await Recordings.forget(r);
    if (mounted) setState(() => _items?.remove(r));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return AdminPage(
      title: 'Recordings',
      padBottom: 24,
      onRefresh: _load,
      children: [
        const Text(
          'Every live and every offline recording is kept on this phone, in Gallery › Al-Asad Live, and listed here so you can save it to the website later. The app never deletes a video from the Gallery.',
          style: TextStyle(fontSize: 13, color: Brand.muted, height: 1.45),
        ),
        const SizedBox(height: 14),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: _red))
        else if (items == null)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator(color: Brand.gold)),
          )
        else if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Text(
              'No recordings on this phone yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Brand.muted),
            ),
          )
        else
          for (final r in items) _card(r),
      ],
    );
  }

  Widget _card(Recording r) {
    final t = r.at;
    String two(int n) => n.toString().padLeft(2, '0');
    final when = '${t.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][t.month - 1]} ${t.year}, ${two(t.hour)}:${two(t.minute)}';
    final busy = Recordings.moving(r.local.path);
    final recording = r.local.path == Recordings.active;
    Widget chip(IconData icon, String text, {bool on = true}) => Container(
      margin: const EdgeInsets.only(right: 6, top: 6),
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(color: on ? const Color(0xFFEAF5EC) : const Color(0xFFF3EDE4), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: on ? const Color(0xFF2E7D4F) : Brand.brown),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: on ? const Color(0xFF2E7D4F) : Brand.brown),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!recording) ...[_player(r), const SizedBox(height: 12)],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.kind == 'offline' ? 'OFFLINE RECORDING' : (r.test ? 'LIVE · PRIVATE TEST' : 'LIVE'),
                      style: const TextStyle(color: Brand.gold, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 0.6),
                    ),
                    Text(
                      r.title,
                      style: const TextStyle(fontFamily: 'Agency', fontSize: 22, color: Brand.brownDark, height: 1.15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [when, if (r.lengthMs > 0) fmtClock(Duration(milliseconds: r.lengthMs)), fmtSize(r.bytes), if (r.height > 0) '${r.height}p'].join(' · '),
                      style: const TextStyle(fontSize: 12.5, color: Brand.muted),
                    ),
                  ],
                ),
              ),
              if (r.inGallery && !recording)
                IconButton(
                  tooltip: 'Remove from this list',
                  onPressed: () => _delete(r),
                  icon: const Icon(Icons.delete_outline_rounded, color: Brand.muted),
                ),
            ],
          ),
          Wrap(
            children: [
              if (recording)
                chip(Icons.fiber_manual_record, 'Recording now', on: false)
              else if (r.inGallery)
                chip(Icons.check_rounded, 'In ${r.gallery}')
              else
                chip(Icons.photo_library_outlined, busy ? 'Moving to the Gallery…' : 'Not in the Gallery yet', on: false),
              if (r.onWebsite) chip(Icons.check_rounded, 'Saved to the website'),
            ],
          ),
          if (!recording) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: GoldButton(r.onWebsite ? 'Upload again' : 'Save to website', dark: true, icon: Icons.cloud_upload_outlined, onTap: () => _website(r)),
                ),
                if (r.local.existsSync() && !busy) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: GoldButton('Save to Gallery', outline: true, busy: busy, onTap: busy ? null : () => _gallery(r)),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
