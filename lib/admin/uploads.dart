import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:background_downloader/background_downloader.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'auth.dart';

/// A file chosen on the phone, copied into the app's cache so it can be uploaded.
class PickedFile {
  PickedFile({required this.name, required this.file, required this.size, required this.mime});
  final String name;
  final File file;
  final int size;
  final String mime;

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
  static const _maxMb = {PickKind.image: 40, PickKind.audio: 50, PickKind.pdf: 60};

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
  static Future<List<PickedFile>> pick(PickKind kind, {bool multiple = false}) async {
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
      if (kind == PickKind.image) {
        out.add(await _toJpeg(copy, f.name));
      } else {
        out.add(PickedFile(name: f.name, file: copy, size: size, mime: mime));
      }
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
    if (bytes.length > 10 * 1024 * 1024) throw UploadException('"$name" is still over 10 MB after shrinking. Please choose a smaller photo.');
    return PickedFile(name: jpgName, file: out, size: bytes.length, mime: 'image/jpeg');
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
}

/// Runs in a background isolate: decode, upright, shrink, flatten on white, encode JPG.
Uint8List? encodePhotoJpeg((String, int, int) args) {
  final (path, maxSide, quality) = args;
  var im = img.decodeImage(File(path).readAsBytesSync());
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
