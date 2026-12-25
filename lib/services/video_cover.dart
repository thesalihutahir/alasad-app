import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../data/video_file.dart';

/// Covers for uploaded videos that have none yet. The website saves a frame
/// from the video as the cover; until it has, the phone takes the same frame
/// itself (10% in, at most one minute; later if that frame is black or flat)
/// and keeps it on the phone. Nothing is ever written back to the website.
class VideoCovers {
  VideoCovers._();

  static const _channel = MethodChannel('alasad/frames');

  /// Finds the saved video file for offline use, set once at start-up.
  static String? Function(String id)? localVideo;

  static final Map<String, Future<String?>> _jobs = {};
  static Future<void> _queue = Future.value();
  static String? _dir;

  /// The image source used in lists for an uploaded video without a cover.
  static String token(String collection, String id) => 'frame:$collection/$id';

  /// The saved cover for a token, if it was already made.
  static String? ready(String token) {
    final d = _dir;
    if (d == null) return null;
    final f = File(_path(d, token));
    return f.existsSync() ? f.path : null;
  }

  static String _path(String dir, String token) => '$dir/${token.substring(6).replaceAll('/', '_')}.jpg';

  /// Makes (or finds) the cover. Returns a file path, or null if it can't.
  static Future<String?> of(String token, {double duration = 0}) => _jobs.putIfAbsent(token, () => _make(token, duration));

  static Future<String?> _make(String token, double duration) async {
    try {
      _dir ??= '${(await getApplicationSupportDirectory()).path}/covers';
      final out = _path(_dir!, token);
      if (File(out).existsSync()) return out;
      final parts = token.substring(6).split('/');
      if (parts.length != 2) return null;
      final source = localVideo?.call(parts[1]) ?? videoFileUrl(parts[0], parts[1]);
      // One at a time, so a long list does not download many videos at once.
      final done = Completer<String?>();
      _queue = _queue.then((_) async {
        try {
          done.complete(await _channel.invokeMethod<String>('cover', {'source': source, 'out': out, 'duration': duration}));
        } catch (_) {
          done.complete(null);
        }
      });
      final path = await done.future;
      return path;
    } catch (_) {
      return null;
    }
  }

  /// Warms the folder path so [ready] works on the first frame.
  static Future<void> init() async {
    try {
      _dir ??= '${(await getApplicationSupportDirectory()).path}/covers';
    } catch (_) {}
  }
}
