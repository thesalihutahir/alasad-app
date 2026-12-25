import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart' show MethodChannel, PlatformException, MissingPluginException, rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// Same choices as the website's Admin (lib/videoUpload.js).
class VideoQuality {
  const VideoQuality(this.id, this.label, this.note, this.side, this.bitrate);
  final String id;
  final String label;
  final String note;
  final int side;
  final int bitrate;
}

const videoQualities = [VideoQuality('small', 'Smaller file', '480p, about 300 MB per hour', 480, 600000), VideoQuality('clear', 'Clearer picture', '720p, about 600 MB per hour', 720, 1270000)];
const videoAudioBitrate = 64000;

/// Uploads the file as it is, without making it smaller (live recordings already in MP4, up to 4 GB).
const originalQuality = VideoQuality('original', 'Original quality', 'as recorded, up to 4 GB', 0, 0);

String fmtSize(num b) => b >= 1073741824 ? '${(b / 1073741824).toStringAsFixed(1)} GB' : (b >= 1048576 ? '${(b / 1048576).round()} MB' : '${math.max(1, (b / 1024).round())} KB');

String fmtDuration(num s) {
  final t = s.round();
  final h = t ~/ 3600;
  final m = (t % 3600) ~/ 60;
  final sec = (t % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}

class VideoUploadError implements Exception {
  VideoUploadError(this.message);
  final String message;
  @override
  String toString() => message;
}

class VideoCancelled implements Exception {}

/// Lets the screen stop a running job.
class VideoCancel {
  bool cancelled = false;
  final _hooks = <void Function()>[];
  void cancel() {
    if (cancelled) return;
    cancelled = true;
    for (final h in List.of(_hooks)) {
      h();
    }
  }

  void Function() on(void Function() hook) {
    _hooks.add(hook);
    return () => _hooks.remove(hook);
  }

  void check() {
    if (cancelled) throw VideoCancelled();
  }
}

/// The finished upload: what the item stores in `videoFile`, plus a picture for the cover.
class VideoResult {
  VideoResult({required this.file, this.cover, required this.before, required this.after});
  final Map<String, dynamic> file;
  final File? cover;
  final int before;
  final int after;
}

/// A video chosen on the phone (the picker keeps its own copy in the app's cache).
class ChosenVideo {
  ChosenVideo(File this._file, this.name, this.size, {this.imprinted = false, this.startMs = 0, this.endMs = 0}) : web = null;

  /// The browser version (iPhone/iPad): the video stays in the browser and is sent as it is.
  ChosenVideo.web(PlatformFile this.web, this.name, this.size) : _file = null, imprinted = false, startMs = 0, endMs = 0;

  final File? _file;
  final PlatformFile? web;
  File get file => _file!;
  String get key => web != null ? 'web:$name:$size' : file.path;
  final String name;
  final int size;

  /// Cut the start and end off before upload (0 = from the start / to the end). The phone's own
  /// file is never changed: only the copy that goes to the website is shorter.
  final int startMs;
  final int endMs;
  bool get trimmed => startMs > 0 || endMs > 0;
  ChosenVideo trim(int start, int end) => web != null ? this : ChosenVideo(file, name, size, imprinted: imprinted, startMs: start, endMs: end);

  /// The video already carries the foundation's imprint (a recording from the live studio).
  final bool imprinted;
}

/// The foundation's imprint artwork for a video of this shape: landscape (AEF-01) when the shown
/// width is at least the height, otherwise portrait (AEF-02). Same files as the website.
String imprintAsset(int width, int height) => width >= height || width <= 0 || height <= 0 ? 'assets/images/live_imprint_land.png' : 'assets/images/live_imprint_port.png';

/// Makes a video smaller on the phone, then uploads it in parts straight to the
/// foundation's video storage, through the website's /api/admin/video-upload.
/// Mirrors the website's Admin step by step, so both make the same files.
class VideoUploader {
  VideoUploader(this.api);
  final AdminApi api;

  static const _ch = MethodChannel('alasad/video');
  static const _record = 'admin_video_upload';
  static const _path = '/api/admin/video-upload';
  static const maxBytes = 4 * 1024 * 1024 * 1024;

  static Future<ChosenVideo?> pick() async {
    final files = await FilePicker.pickFiles(type: FileType.video);
    if (kIsWeb) {
      if (files.isEmpty) return null;
      final f = files.first;
      return ChosenVideo.web(f, f.name, await f.length() ?? 0);
    }
    if (files.isEmpty || files.first.path == null) return null;
    final f = files.first;
    final file = File(f.path!);
    return ChosenVideo(file, f.name, await file.length());
  }

  // ---- what we remember about the last upload ---------------------------------
  static Future<Map<String, dynamic>> _read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final s = prefs.getString(_record);
      return s == null ? {} : (jsonDecode(s) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  static Future<void> _save(Map<String, dynamic> r) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_record, jsonEncode(r));
    } catch (_) {}
  }

  /// Forget the last upload. Call after its item is saved, so the same file is never attached twice.
  static Future<void> clearRecord() async {
    final r = await _read();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_record);
    } catch (_) {}
    final stored = '${r['stored'] ?? ''}';
    if (stored.isNotEmpty) {
      try {
        await File(stored).delete();
      } catch (_) {}
    }
  }

  /// Stop for good and delete the parts already sent.
  Future<void> discard() async {
    final r = await _read();
    if ('${r['key'] ?? ''}'.isNotEmpty && '${r['uploadId'] ?? ''}'.isNotEmpty && r['done'] != true) {
      unawaited(api.post(_path, {'action': 'abort', 'key': r['key'], 'uploadId': r['uploadId']}).then((_) {}, onError: (_) {}));
    }
    await clearRecord();
  }

  /// The video's shown size (after rotation) and length, or null if it cannot be read.
  static Future<Map<String, dynamic>?> probeFile(String path) async {
    try {
      return await _ch.invokeMapMethod<String, dynamic>('probe', {'path': path});
    } catch (_) {
      return null;
    }
  }

  /// A still picture from the video (JPEG), or null.
  static Future<File?> frameOf(String path, String out, {int atMs = 0, int maxSide = 720}) async {
    try {
      await _ch.invokeMethod('frame', {'path': path, 'out': out, 'atMs': atMs, 'maxSide': maxSide});
      final f = File(out);
      return await f.exists() && await f.length() > 0 ? f : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _probe(String path) async {
    try {
      return await _ch.invokeMapMethod<String, dynamic>('probe', {'path': path});
    } on PlatformException {
      return null;
    }
  }

  /// Keeps the app alive with a notification while the work runs (locked phone, other apps).
  static Future<void> keepAlive(String title, String text, [int progress = -1]) async {
    try {
      await _ch.invokeMethod('keepAlive', {'title': title, 'text': text, 'progress': progress});
    } catch (_) {}
  }

  static Future<void> release() async {
    try {
      await _ch.invokeMethod('release');
    } catch (_) {}
  }

  /// Runs the whole job. [onStage] gets "prepare" / "upload"; [onProgress] 0..1 for that stage;
  /// [onWaiting] true while the connection is down. [askOriginal] is asked before a file that
  /// could not be made smaller is sent as it is (returns false to stop).
  Future<VideoResult> run(
    ChosenVideo chosen,
    VideoQuality quality, {
    required void Function(String stage) onStage,
    required void Function(double p) onProgress,
    void Function(bool waiting)? onWaiting,
    required Future<bool> Function(int bytes) askOriginal,
    required VideoCancel cancel,
    bool imprint = false,
  }) async {
    if (chosen.web != null) return _runWeb(chosen, onStage: onStage, onProgress: onProgress, onWaiting: onWaiting, cancel: cancel, imprint: imprint);
    // Drawing the imprint means making the video again, whatever its size.
    if (chosen.imprinted) imprint = false;
    final file = chosen.file;
    final size = chosen.size;
    final probe = await _probe(file.path).catchError((Object _) => null, test: (e) => e is MissingPluginException);
    if (probe == null) throw VideoUploadError('That file could not be opened as a video. Please choose another file.');
    if ('${probe['videoMime'] ?? ''}'.isEmpty) throw VideoUploadError('That file has no video in it. Please choose a video file.');
    final fullS = ((probe['durationMs'] as num?) ?? 0) / 1000;
    final trim = chosen.trimmed;
    final durationS = !trim ? fullS : ((chosen.endMs > 0 ? chosen.endMs / 1000 : fullS) - chosen.startMs / 1000).clamp(1, fullS > 0 ? fullS : 1e9).toDouble();
    final w = (probe['width'] as num?)?.toInt() ?? 0;
    final h = (probe['height'] as num?)?.toInt() ?? 0;
    final audio = '${probe['audioMime'] ?? ''}';
    final container = '${probe['container'] ?? ''}';
    final isMp4 = container == 'video/mp4' || (container.isEmpty && chosen.name.toLowerCase().endsWith('.mp4'));
    final usable = isMp4 && probe['videoMime'] == 'video/avc' && (audio.isEmpty || audio == 'audio/mp4a-latm');
    final small = quality.side == 0 || (durationS > 0 && size * 8 / durationS <= (quality.bitrate + videoAudioBitrate) * 1.25);
    final modified = (await file.lastModified()).millisecondsSinceEpoch;
    final fp = [chosen.name, size, modified, quality.id, if (imprint) 'imprint', if (trim) 'trim${chosen.startMs}-${chosen.endMs}'].join('|');

    File out = file;
    var rec = await _read();
    final stored = '${rec['stored'] ?? ''}';
    if (rec['fp'] == fp && rec['prepared'] == true && (stored.isEmpty || await File(stored).exists())) {
      // Same file as last time and already made smaller: use that copy (and resume its upload).
      out = stored.isEmpty ? file : File(stored);
    } else {
      await discard();
      rec = {};
      if (imprint || trim || !(usable && small)) {
        onStage('prepare');
        final dir = await getApplicationSupportDirectory();
        final target = File('${dir.path}/video_${DateTime.now().millisecondsSinceEpoch}.mp4');
        final need = (durationS * (quality.bitrate + videoAudioBitrate) / 8 * 1.2).round() + 100 * 1048576;
        final free = await _ch.invokeMethod<num>('freeSpace', {'path': dir.path}).catchError((Object _) => -1);
        if (free != null && free >= 0 && free < need) {
          throw VideoUploadError('There is not enough free space on this phone to prepare the video (about ${fmtSize(need)} is needed). Free some space and try again.');
        }
        File? slimmed;
        try {
          _ch.setMethodCallHandler((call) async {
            if (call.method == 'progress') onProgress((call.arguments as num).toDouble().clamp(0, 1));
          });
          final off = cancel.on(() => _ch.invokeMethod('cancel').catchError((Object _) {}));
          try {
            final art = imprint ? (await rootBundle.load(imprintAsset(w, h))).buffer.asUint8List() : null;
            // "Original quality" that still has to be made again (imprint or trim): keep its own sharpness.
            final bitrate = quality.side > 0 ? quality.bitrate : math.max(2000000, fullS > 0 ? (size * 8 / fullS).round() : 0);
            await _ch.invokeMethod('slim', {
              'path': file.path,
              'out': target.path,
              'side': quality.side,
              'bitrate': bitrate,
              'audioBitrate': videoAudioBitrate,
              'imprint': art,
              'startMs': chosen.startMs,
              'endMs': chosen.endMs,
            });
          } finally {
            off();
          }
          slimmed = target;
          if (!imprint && !trim && usable && await target.length() >= size * 0.9) {
            slimmed = null; // not worth it
            await target.delete();
          }
        } on PlatformException catch (e) {
          try {
            await target.delete();
          } catch (_) {}
          if (cancel.cancelled || e.code == 'cancelled') throw VideoCancelled();
          if (imprint) {
            throw VideoUploadError('This phone could not add the imprint to that video. Turn the imprint off to upload it as it is, or try another copy of it (MP4 works best).');
          }
          if (!usable) {
            throw VideoUploadError('This phone could not convert that video. Please try another copy of it (MP4 works best), or upload it from the website on a computer.');
          }
          if (!await askOriginal(size)) throw VideoCancelled();
        } finally {
          _ch.setMethodCallHandler(null);
        }
        cancel.check();
        if (slimmed != null) out = slimmed;
      }
      rec = {'fp': fp, 'prepared': true, 'stored': out.path == file.path ? '' : out.path, 'size': await out.length(), 'at': DateTime.now().millisecondsSinceEpoch};
      await _save(rec);
    }

    // Measure what will be sent, and take a picture for the cover.
    final info = await _probe(out.path) ?? probe;
    final dur = (((info['durationMs'] as num?) ?? 0) / 1000).round();
    File? cover;
    try {
      final dir = await getTemporaryDirectory();
      final c = File('${dir.path}/cover_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await _ch.invokeMethod('frame', {'path': out.path, 'out': c.path, 'atMs': math.min(dur * 100, 60000), 'maxSide': 1280});
      if (await c.exists() && await c.length() > 0) cover = c;
    } catch (_) {
      // The cover can be added by hand.
    }

    final outSize = await out.length();
    if (outSize > maxBytes) throw VideoUploadError('That video is larger than 4 GB even after making it smaller. Please split it into parts.');
    onStage('upload');
    onProgress(0);
    final up = await _upload((a, b) => out.openRead(a, b), outSize, rec, onProgress: (b) => onProgress(b / outSize), onWaiting: onWaiting, cancel: cancel);
    return VideoResult(
      file: {
        'key': up['key'],
        'size': up['size'],
        'duration': dur,
        'width': (info['width'] as num?)?.toInt() ?? w,
        'height': (info['height'] as num?)?.toInt() ?? h,
        'imprint': imprint || chosen.imprinted,
      },
      cover: cover,
      before: size,
      after: outSize,
    );
  }

  /// The browser version: no converting in a browser, so the video goes as it is (MP4 from the
  /// iPhone's camera is fine). The imprint and trimming need the Android app.
  Future<VideoResult> _runWeb(
    ChosenVideo chosen, {
    required void Function(String stage) onStage,
    required void Function(double p) onProgress,
    void Function(bool waiting)? onWaiting,
    required VideoCancel cancel,
    bool imprint = false,
  }) async {
    if (imprint) throw VideoUploadError('Adding the imprint needs the Android app. Turn it off to upload the video as it is.');
    final f = chosen.web!;
    final size = chosen.size;
    if (size <= 0) throw VideoUploadError('That file could not be read. Please choose it again.');
    if (size > maxBytes) throw VideoUploadError('That video is larger than 4 GB. Please split it into parts.');
    final rec = <String, dynamic>{};
    onStage('upload');
    onProgress(0);
    final up = await _upload((a, b) => f.xFile.openRead(a, b), size, rec, onProgress: (b) => onProgress(b / size), onWaiting: onWaiting, cancel: cancel);
    return VideoResult(file: {'key': up['key'], 'size': up['size'], 'duration': 0, 'width': 0, 'height': 0, 'imprint': false}, cover: null, before: size, after: size);
  }

  /// A link the administrator can watch the uploaded file with.
  /// A cover picture taken from an uploaded video, for items that have none (JPEG on this phone).
  Future<File> coverFromUpload(String key, num durationSec) async {
    final url = await previewUrl(key);
    if (url.isEmpty) throw VideoUploadError('The video link could not be made.');
    final dir = await getTemporaryDirectory();
    final out = File('${dir.path}/cover_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await _ch.invokeMethod('frame', {'path': url, 'out': out.path, 'atMs': math.min(durationSec * 100, 60000).round(), 'maxSide': 1280});
    return out;
  }

  /// For the design previews only.
  static String? debugPreviewUrl;

  Future<String> previewUrl(String key) async => debugPreviewUrl ?? '${(await api.post(_path, {'action': 'preview', 'key': key}))['url'] ?? ''}';

  // ---- upload ----------------------------------------------------------------------
  Future<Map<String, dynamic>> _call(Map<String, dynamic> body, VideoCancel cancel, void Function(bool)? onWaiting) async {
    for (var n = 0; ; n++) {
      cancel.check();
      try {
        final r = await api.post(_path, body);
        onWaiting?.call(false);
        return r;
      } on AdminApiException catch (e) {
        final temporary = e.status == 0 || (e.status >= 500 && e.code != 'videos_not_configured' && n < 5);
        if (!temporary) rethrow;
        onWaiting?.call(true);
        await _wait(math.min(15000, 1000 * (1 << math.min(n, 4))), cancel);
      }
    }
  }

  static Future<void> _wait(int ms, VideoCancel cancel) async {
    final done = Completer<void>();
    final t = Timer(Duration(milliseconds: ms), () => done.isCompleted ? null : done.complete());
    final off = cancel.on(() {
      t.cancel();
      if (!done.isCompleted) done.completeError(VideoCancelled());
    });
    try {
      await done.future;
    } finally {
      off();
    }
  }

  Future<Map<String, dynamic>> _upload(
    Stream<List<int>> Function(int start, int end) read,
    int size,
    Map<String, dynamic> rec, {
    required void Function(int) onProgress,
    void Function(bool)? onWaiting,
    required VideoCancel cancel,
  }) async {
    Future<void> remember(Map<String, dynamic> patch) async {
      rec = {...rec, ...patch, 'at': DateTime.now().millisecondsSinceEpoch};
      await _save(rec);
    }

    final day = DateTime.now().millisecondsSinceEpoch - ((rec['at'] as num?) ?? 0) < 86400000;
    if (rec['done'] == true && rec['upSize'] == size && day && '${rec['key'] ?? ''}'.isNotEmpty) return {'key': rec['key'], 'size': size};

    Future<void> begin() async {
      final s = await _call({'action': 'start', 'size': size}, cancel, onWaiting);
      await remember({'key': s['key'], 'uploadId': s['uploadId'], 'upSize': size, 'done': false});
    }

    if ('${rec['uploadId'] ?? ''}'.isEmpty || rec['done'] == true || rec['upSize'] != size) await begin();

    for (var round = 0; ; round++) {
      final ids = {'key': rec['key'], 'uploadId': rec['uploadId'], 'size': size};
      Map<String, dynamic> plan;
      try {
        plan = await _call({'action': 'resume', ...ids}, cancel, onWaiting);
      } on AdminApiException catch (e) {
        if (e.code != 'upload_expired' || round > 5) rethrow;
        await begin();
        continue;
      }
      final partSize = (plan['partSize'] as num).toInt();
      int sizeOf(int n) => math.min(partSize, size - (n - 1) * partSize);
      final sent = <int, int>{for (final n in (plan['done'] as List? ?? const [])) (n as num).toInt(): sizeOf((n).toInt())};
      void report() => onProgress(sent.values.fold(0, (a, b) => a + b));
      report();

      final queue = [for (final p in (plan['parts'] as List? ?? const [])) (p as Map).cast<String, dynamic>()];
      final batch = VideoCancel(); // one worker failing for good stops the others
      final offOuter = cancel.on(batch.cancel);
      Object? refused;
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          final part = queue.removeAt(0);
          final number = (part['number'] as num).toInt();
          final start = (number - 1) * partSize;
          for (var n = 0; ; n++) {
            try {
              await _put('${part['url']}', read, start, sizeOf(number), batch, (b) {
                sent[number] = math.min(b, sizeOf(number));
                onWaiting?.call(false);
                report();
              });
              sent[number] = sizeOf(number);
              onWaiting?.call(false);
              report();
              break;
            } on VideoCancelled {
              rethrow;
            } catch (e) {
              sent.remove(number);
              report();
              if (batch.cancelled) throw VideoCancelled();
              if (e is _PartError && e.status != 429 && e.status < 500) {
                refused = e; // link expired or upload gone: ask for new links
                batch.cancel();
                rethrow;
              }
              onWaiting?.call(true);
              await _wait(math.min(15000, 1000 * (1 << math.min(n, 4))), batch);
            }
          }
        }
      }

      final results = await Future.wait([for (var i = 0; i < 3; i++) worker().then<Object?>((_) => null, onError: (Object e) => e)]);
      offOuter();
      cancel.check();
      final failed = results.any((r) => r != null);
      if (failed && round >= 5) throw VideoUploadError('The upload was refused. Please try again later.');
      if (refused != null || failed) continue;

      try {
        final done = await _call({'action': 'complete', ...ids}, cancel, onWaiting);
        await remember({'done': true, 'uploadId': null});
        return {'key': done['key'], 'size': done['size']};
      } on AdminApiException catch (e) {
        if (!const ['incomplete', 'upload_expired'].contains(e.code) || round >= 5) rethrow;
      }
    }
  }

  /// One part. Gives up when nothing has moved for a minute, so a dead connection is noticed.
  static Future<void> _put(String url, Stream<List<int>> Function(int start, int end) read, int start, int length, VideoCancel cancel, void Function(int bytes) onBytes) async {
    cancel.check();
    if (kIsWeb) {
      // A browser sends each part in one piece (8 MiB): progress moves part by part.
      final bytes = <int>[];
      await for (final c in read(start, start + length)) {
        bytes.addAll(c);
      }
      cancel.check();
      final res = await http.put(Uri.parse(url), body: bytes).timeout(const Duration(minutes: 3), onTimeout: () => throw _PartError(0, 'stalled'));
      if (res.statusCode < 200 || res.statusCode >= 300) throw _PartError(res.statusCode);
      onBytes(length);
      return;
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    Timer? idle;
    var stalled = false;
    void alive() {
      idle?.cancel();
      idle = Timer(const Duration(seconds: 60), () {
        stalled = true;
        client.close(force: true);
      });
    }

    final off = cancel.on(() => client.close(force: true));
    try {
      alive();
      final req = await client.openUrl('PUT', Uri.parse(url));
      req.contentLength = length;
      var sent = 0;
      await req.addStream(
        read(start, start + length).map((chunk) {
          sent += chunk.length;
          alive();
          onBytes(sent);
          return chunk;
        }),
      );
      final res = await req.close();
      await res.drain<void>();
      if (res.statusCode < 200 || res.statusCode >= 300) throw _PartError(res.statusCode);
    } on _PartError {
      rethrow;
    } catch (e) {
      if (cancel.cancelled) throw VideoCancelled();
      throw _PartError(0, stalled ? 'stalled' : '$e');
    } finally {
      idle?.cancel();
      off();
      client.close(force: true);
    }
  }
}

class _PartError implements Exception {
  _PartError(this.status, [this.detail = '']);
  final int status;
  final String detail;
  @override
  String toString() => 'part $status $detail';
}
