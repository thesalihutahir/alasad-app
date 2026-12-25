import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:background_downloader/background_downloader.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/services.dart' show MethodChannel, PlatformException, MissingPluginException;
import 'package:image/image.dart' as img;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'auth.dart';

/// A file chosen on the phone, copied into the app's cache so it can be uploaded.
class PickedFile {
  // ignore: prefer_initializing_formals
  PickedFile({required this.name, File? file, required this.size, required this.mime, this.bytes}) : _file = file;
  final String name;
  final File? _file;
  final int size;
  final String mime;

  /// In the browser (iPhone web app) there are no files on disk: the picked bytes instead.
  final Uint8List? bytes;

  File get file => _file!;
  bool get inMemory => bytes != null;

  String get sizeLabel => '${(size / (1024 * 1024)).toStringAsFixed(2)} MB';
  String get extension => name.contains('.') ? name.split('.').last.toUpperCase() : '';
}

enum PickKind { image, audio, pdf }

class UploadException implements Exception {
  UploadException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Picks files and uploads them to the same Firebase Storage folders the
/// website's Admin uses. Uploads run under the administrator's account, so
/// the Storage security rules (active admins only, type and size limits) apply.
class Uploads {
  Uploads(this.auth);
  final AdminAuth auth;

  // Photos may be large when picked: they are shrunk to a light JPG before upload.
  // Photos and audio may be large when picked: they are made lighter before upload.
  static const _maxMb = {PickKind.image: 40, PickKind.audio: 300, PickKind.pdf: 60};

  /// Largest file the Storage rules accept after conversion.
  static const _uploadMaxMb = {PickKind.image: 10, PickKind.audio: 50, PickKind.pdf: 60};

  /// Same audio rule as the website's Admin: mono AAC (.m4a), 44.1 kHz, 64 kbps.
  /// Files already at 72 kbps or less are uploaded as they are.
  static const audioBitrate = 64000;
  static const audioSkipAtOrBelow = 72000;
  static const _audio = MethodChannel('alasad/audio');

  /// Same photo rule as the website's Admin: longest side at most this, never enlarged...
  static const photoMaxSide = 2048;

  /// ...saved as JPG at this quality (no visible loss, much smaller files).
  static const photoQuality = 85;

  static const _mimeByExt = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'mp3': 'audio/mpeg',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'flac': 'audio/flac',
    'webm': 'audio/webm',
    'opus': 'audio/ogg',
    'pdf': 'application/pdf',
  };

  /// Opens the phone's file picker. Returns an empty list when cancelled.
  /// Throws [UploadException] with a readable message for a wrong type or size.
  /// [onPrepare] reports progress (0..1) while a file is made lighter, with a label; null when done.
  static Future<List<PickedFile>> pick(PickKind kind, {bool multiple = false, void Function(String label, double? progress)? onPrepare}) async {
    final List<PlatformFile> files;
    switch (kind) {
      case PickKind.image:
        files = await FilePicker.pickFiles(type: FileType.image);
      case PickKind.audio:
        files = await FilePicker.pickFiles(type: FileType.audio);
      case PickKind.pdf:
        files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf']);
    }
    final chosen = multiple ? files : files.take(1).toList();
    if (kIsWeb) return _pickWeb(kind, chosen, onPrepare);
    final dir = await getTemporaryDirectory();
    final out = <PickedFile>[];
    for (final f in chosen) {
      final ext = (f.extension ?? '').toLowerCase();
      final mime = _mimeByExt[ext] ?? '';
      final ok = switch (kind) {
        PickKind.image => mime.startsWith('image/'),
        PickKind.audio => mime.startsWith('audio/'),
        PickKind.pdf => mime == 'application/pdf',
      };
      if (!ok) throw UploadException('"${f.name}" is not a supported ${kind.name} file.');
      final size = await f.length() ?? 0;
      final limit = _maxMb[kind]!;
      if (size > limit * 1024 * 1024) throw UploadException('"${f.name}" is ${(size / 1048576).toStringAsFixed(1)} MB. The limit is $limit MB.');
      final copy = File('${dir.path}/up_${DateTime.now().microsecondsSinceEpoch}_${safeFileName(f.name)}');
      final sink = copy.openWrite();
      await sink.addStream(f.readAsByteStream());
      await sink.close();
      PickedFile picked;
      if (kind == PickKind.image) {
        onPrepare?.call('Preparing "${f.name}"', null);
        picked = await _toJpeg(copy, f.name);
      } else if (kind == PickKind.audio) {
        picked = await _slimAudio(PickedFile(name: f.name, file: copy, size: size, mime: mime), onPrepare);
      } else {
        picked = PickedFile(name: f.name, file: copy, size: size, mime: mime);
      }
      onPrepare?.call('', null);
      final max = _uploadMaxMb[kind]!;
      if (picked.size > max * 1024 * 1024) throw UploadException('"${f.name}" is ${(picked.size / 1048576).toStringAsFixed(1)} MB after making it lighter. The limit is $max MB.');
      out.add(picked);
    }
    return out;
  }

  /// The browser version: the same checks and the same light JPG for photos; audio goes as it is
  /// (no phone encoder in a browser), within the same size limit.
  static Future<List<PickedFile>> _pickWeb(PickKind kind, List<PlatformFile> chosen, void Function(String, double?)? onPrepare) async {
    final out = <PickedFile>[];
    for (final f in chosen) {
      final ext = (f.extension ?? '').toLowerCase();
      final mime = _mimeByExt[ext] ?? '';
      final ok = switch (kind) {
        PickKind.image => mime.startsWith('image/'),
        PickKind.audio => mime.startsWith('audio/'),
        PickKind.pdf => mime == 'application/pdf',
      };
      if (!ok) throw UploadException('"${f.name}" is not a supported ${kind.name} file.');
      final size = await f.length() ?? 0;
      final max = _uploadMaxMb[kind]!;
      if (kind != PickKind.image && size > max * 1024 * 1024) {
        throw UploadException('"${f.name}" is ${(size / 1048576).toStringAsFixed(1)} MB. The limit here is $max MB; on Android the app makes audio lighter first.');
      }
      final raw = await f.readAsBytes();
      if (kind == PickKind.image) {
        onPrepare?.call('Preparing "${f.name}"', null);
        final jpg = encodePhotoJpegBytes((raw, photoMaxSide, photoQuality));
        if (jpg == null) throw UploadException('"${f.name}" could not be read as a photo. Try a JPG or PNG.');
        final base = f.name.contains('.') ? f.name.substring(0, f.name.lastIndexOf('.')) : f.name;
        out.add(PickedFile(name: '$base.jpg', size: jpg.length, mime: 'image/jpeg', bytes: jpg));
      } else {
        out.add(PickedFile(name: f.name, size: raw.length, mime: mime, bytes: raw));
      }
      onPrepare?.call('', null);
    }
    return out;
  }

  /// Every photo is uploaded as a light JPG: rotated upright, longest side at most
  /// [photoMaxSide], transparent parts on white, location and camera data removed.
  static Future<PickedFile> _toJpeg(File source, String name) async {
    final bytes = await compute(encodePhotoJpeg, (source.path, photoMaxSide, photoQuality));
    if (bytes == null) throw UploadException('"$name" could not be read as a photo. Try a JPG or PNG.');
    final base = name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
    final jpgName = '$base.jpg';
    final out = File('${source.parent.path}/up_${DateTime.now().microsecondsSinceEpoch}_${safeFileName(jpgName)}');
    await out.writeAsBytes(bytes, flush: true);
    try {
      await source.delete();
    } catch (_) {}
    return PickedFile(name: jpgName, file: out, size: bytes.length, mime: 'image/jpeg');
  }

  /// Re-encodes speech to mono 64 kbps AAC with the phone's own encoder. Keeps the
  /// original when it is already light, when the result is not at least 10% smaller,
  /// or when anything fails.
  static Future<PickedFile> _slimAudio(PickedFile f, void Function(String, double?)? onPrepare) async {
    try {
      final probe = await _audio.invokeMapMethod<String, dynamic>('probe', {'path': f.file.path});
      final ms = (probe?['durationMs'] as num?)?.toInt() ?? 0;
      if (ms <= 0) return f;
      final kbps = f.size * 8 / (ms / 1000);
      if (kbps <= audioSkipAtOrBelow) return f;
      final base = f.name.contains('.') ? f.name.substring(0, f.name.lastIndexOf('.')) : f.name;
      final name = '$base.m4a';
      final out = File('${f.file.parent.path}/up_${DateTime.now().microsecondsSinceEpoch}_${safeFileName(name)}');
      final label = 'Making "${f.name}" lighter';
      onPrepare?.call(label, 0);
      _audio.setMethodCallHandler((call) async {
        if (call.method == 'progress') onPrepare?.call(label, (call.arguments as num).toDouble());
      });
      await _audio.invokeMethod('toAac', {'path': f.file.path, 'out': out.path, 'bitrate': audioBitrate, 'rate': 44100});
      final newSize = await out.length();
      if (newSize <= 0 || newSize > f.size * 0.9) {
        try {
          await out.delete();
        } catch (_) {}
        return f;
      }
      try {
        await f.file.delete();
      } catch (_) {}
      return PickedFile(name: name, file: out, size: newSize, mime: 'audio/mp4');
    } on MissingPluginException {
      return f;
    } on PlatformException {
      return f;
    } finally {
      _audio.setMethodCallHandler(null);
    }
  }

  /// Same rule as the website: ASCII letters and digits only, keeps the extension.
  static String safeFileName(String name) {
    final dot = name.lastIndexOf('.');
    final ext = dot > 0 ? name.substring(dot + 1).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '') : '';
    var base = (dot > 0 ? name.substring(0, dot) : name).replaceAll(RegExp(r'[^\w\- ]+'), '').trim().replaceAll(RegExp(r'\s+'), '-');
    if (base.length > 60) base = base.substring(0, 60);
    if (base.isEmpty) base = 'file';
    final e = ext.length > 6 ? ext.substring(0, 6) : ext;
    return e.isEmpty ? base : '$base.$e';
  }

  // ---- Storage bucket ----------------------------------------------------------

  static const _definedBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const _kBucket = 'admin.bucket';
  static String? _bucket;

  /// Learns the bucket name from any existing file link (they all contain
  /// /v0/b/(bucket)/o/), so no extra build setting is needed.
  static Future<void> learnBucketFrom(Iterable<Map<String, dynamic>> docs) async {
    if (_definedBucket.isNotEmpty || _bucket != null) return;
    final re = RegExp(r'firebasestorage\.googleapis\.com/v0/b/([^/]+)/o/');
    for (final d in docs) {
      for (final v in d.values) {
        if (v is String) {
          final m = re.firstMatch(v);
          if (m != null) {
            _bucket = m.group(1);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_kBucket, _bucket!);
            return;
          }
        }
      }
    }
  }

  static Future<String> bucket() async {
    if (_definedBucket.isNotEmpty) return _definedBucket;
    if (_bucket != null) return _bucket!;
    final prefs = await SharedPreferences.getInstance();
    return _bucket = prefs.getString(_kBucket) ?? '${AppConfig.projectId}.firebasestorage.app';
  }

  // ---- upload ------------------------------------------------------------------

  /// Uploads [file] to `folder/<time>_<name>` and returns its public download link.
  Future<String> upload(PickedFile file, String folder, {void Function(double)? onProgress, bool attachment = false}) async {
    final token = await auth.idToken();
    if (token == null) throw UploadException('Please sign in again.');
    final b = await bucket();
    final objectPath = '$folder/${DateTime.now().millisecondsSinceEpoch}_${safeFileName(file.name)}';
    if (file.inMemory) return _uploadBytes(file, b, objectPath, token, onProgress: onProgress, attachment: attachment);
    final task = UploadTask(
      url: 'https://firebasestorage.googleapis.com/v0/b/$b/o',
      urlQueryParameters: {'uploadType': 'media', 'name': objectPath},
      filename: file.file.uri.pathSegments.last,
      baseDirectory: BaseDirectory.temporary,
      headers: {'Authorization': 'Firebase $token'},
      post: 'binary',
      mimeType: file.mime,
      updates: Updates.statusAndProgress,
      displayName: file.name,
      retries: 2,
    );
    final result = await FileDownloader().upload(
      task,
      onProgress: (p) {
        if (p >= 0 && onProgress != null) onProgress(p);
      },
    );
    if (result.status != TaskStatus.complete) {
      final code = result.responseStatusCode ?? 0;
      if (code == 403) throw UploadException('Upload refused. Only active administrators can upload, and the file must be the right type and size.');
      throw UploadException('Upload failed. Please check your connection and try again.');
    }
    String dlToken = '';
    try {
      final j = jsonDecode(result.responseBody ?? '{}') as Map<String, dynamic>;
      dlToken = '${j['downloadTokens'] ?? ''}'.split(',').first;
    } catch (_) {}
    final encoded = Uri.encodeComponent(objectPath);
    if (attachment) {
      // Same as the website: audio downloads save with their original name.
      try {
        await http.patch(
          Uri.parse('https://firebasestorage.googleapis.com/v0/b/$b/o/$encoded'),
          headers: {'Authorization': 'Firebase $token', 'Content-Type': 'application/json'},
          body: jsonEncode({'contentDisposition': 'attachment; filename="${file.name.replaceAll('"', '')}"'}),
        );
      } catch (_) {}
    }
    try {
      await file.file.delete();
    } catch (_) {}
    return 'https://firebasestorage.googleapis.com/v0/b/$b/o/$encoded?alt=media${dlToken.isEmpty ? '' : '&token=$dlToken'}';
  }

  /// Browser upload: the same Storage request, sent from memory in pieces so progress shows.
  Future<String> _uploadBytes(PickedFile file, String b, String objectPath, String token, {void Function(double)? onProgress, bool attachment = false}) async {
    final bytes = file.bytes!;
    final req = http.StreamedRequest('POST', Uri.parse('https://firebasestorage.googleapis.com/v0/b/$b/o?uploadType=media&name=${Uri.encodeQueryComponent(objectPath)}'));
    req.headers['Authorization'] = 'Firebase $token';
    req.headers['Content-Type'] = file.mime;
    req.contentLength = bytes.length;
    final send = req.send();
    const piece = 256 * 1024;
    for (var i = 0; i < bytes.length; i += piece) {
      req.sink.add(bytes.sublist(i, i + piece > bytes.length ? bytes.length : i + piece));
      onProgress?.call((i + piece).clamp(0, bytes.length) / bytes.length);
      await Future<void>.delayed(Duration.zero);
    }
    await req.sink.close();
    final res = await http.Response.fromStream(await send);
    if (res.statusCode == 403) throw UploadException('Upload refused. Only active administrators can upload, and the file must be the right type and size.');
    if (res.statusCode < 200 || res.statusCode >= 300) throw UploadException('Upload failed. Please check your connection and try again.');
    String dlToken = '';
    try {
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      dlToken = '${j['downloadTokens'] ?? ''}'.split(',').first;
    } catch (_) {}
    final encoded = Uri.encodeComponent(objectPath);
    if (attachment) {
      try {
        await http.patch(
          Uri.parse('https://firebasestorage.googleapis.com/v0/b/$b/o/$encoded'),
          headers: {'Authorization': 'Firebase $token', 'Content-Type': 'application/json'},
          body: jsonEncode({'contentDisposition': 'attachment; filename="${file.name.replaceAll('"', '')}"'}),
        );
      } catch (_) {}
    }
    return 'https://firebasestorage.googleapis.com/v0/b/$b/o/$encoded?alt=media${dlToken.isEmpty ? '' : '&token=$dlToken'}';
  }
}

/// Runs in a background isolate: decode, upright, shrink, flatten on white, encode JPG.
Uint8List? encodePhotoJpeg((String, int, int) args) {
  final (path, maxSide, quality) = args;
  return encodePhotoJpegBytes((File(path).readAsBytesSync(), maxSide, quality));
}

/// The same from bytes (the browser version has no files).
Uint8List? encodePhotoJpegBytes((Uint8List, int, int) args) {
  final (bytes, maxSide, quality) = args;
  var im = img.decodeImage(bytes);
  if (im == null) return null;
  im = img.bakeOrientation(im);
  final longest = im.width > im.height ? im.width : im.height;
  if (longest > maxSide) {
    im = im.width >= im.height ? img.copyResize(im, width: maxSide, interpolation: img.Interpolation.cubic) : img.copyResize(im, height: maxSide, interpolation: img.Interpolation.cubic);
  }
  if (im.hasAlpha) {
    final bg = img.Image(width: im.width, height: im.height);
    img.fill(bg, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(bg, im);
    im = bg;
  }
  im.exif = img.ExifData();
  return img.encodeJpg(im, quality: quality);
}
