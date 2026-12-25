import '../config.dart';
import 'content.dart';

/// A video uploaded through the website admin (stored on Cloudflare R2).
/// When an item has one, it is played instead of the YouTube video.
class VideoFile {
  const VideoFile({required this.size, required this.duration, required this.width, required this.height});
  final int size;
  final double duration;
  final int width;
  final int height;

  double get aspectRatio => width > 0 && height > 0 ? width / height : 16 / 9;
}

VideoFile? videoFileOf(Doc d) {
  final v = d['videoFile'];
  if (v is! Map || '${v['key'] ?? ''}'.trim().isEmpty) return null;
  num n(String k) => v[k] is num ? v[k] as num : num.tryParse('${v[k] ?? ''}') ?? 0;
  return VideoFile(size: n('size').toInt(), duration: n('duration').toDouble(), width: n('width').toInt(), height: n('height').toInt());
}

/// True when the item has something to watch (an uploaded file or YouTube).
bool hasVideo(Doc d) => videoFileOf(d) != null || d.s('videoId').isNotEmpty;

/// The website's permanent address for an uploaded video. It redirects to a
/// short-lived link, so it is asked again whenever playback or a download starts.
String videoFileUrl(String collection, String id, {bool download = false}) => '${AppConfig.siteUrl}/api/video/$collection/$id${download ? '?download=1' : ''}';
