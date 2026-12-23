// Runs the Admin app's audio slimmer (alasad/audio, Android MediaCodec) on an
// emulator: a 30 s stereo 48 kHz tone must come out as mono AAC .m4a of the same
// length at about 64 kbps. CI reads the AUDIO_SLIM_RESULT line from logcat.
// Then the video slimmer (alasad/video, Media3 Transformer): CI pushes a 1080p
// 60 fps H.264 clip with stereo sound; it must come out as 480p H.264 with mono
// AAC, about 664 kbps, with a cover picture (VIDEO_SLIM_RESULT line).
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:alasad_app/admin/admin_push.dart';
import 'package:alasad_app/admin/live.dart';
import 'package:alasad_app/admin/video_upload.dart';
import 'package:alasad_app/admin/live_stage.dart';
import 'package:image/image.dart' as img;
import 'package:alasad_app/config.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

Uint8List _stereoTone(int seconds, {int rate = 48000}) {
  final frames = rate * seconds;
  final dataBytes = frames * 4;
  final b = ByteData(44 + dataBytes);
  void str(int o, String s) => s.codeUnits.asMap().forEach((i, c) => b.setUint8(o + i, c));
  str(0, 'RIFF');
  b.setUint32(4, 36 + dataBytes, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 2, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 4, Endian.little);
  b.setUint16(32, 4, Endian.little);
  b.setUint16(34, 16, Endian.little);
  str(36, 'data');
  b.setUint32(40, dataBytes, Endian.little);
  for (var i = 0; i < frames; i++) {
    final v = (sin(2 * pi * 440 * i / rate) * 12000).round();
    b.setInt16(44 + i * 4, v, Endian.little);
    b.setInt16(46 + i * 4, v, Endian.little);
  }
  return b.buffer.asUint8List();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text('audio check')),
    ),
  );
  const ch = MethodChannel('alasad/audio');
  try {
    final dir = await getTemporaryDirectory();
    final src = File('${dir.path}/tone.wav')..writeAsBytesSync(_stereoTone(30));
    final out = File('${dir.path}/tone.m4a');
    final sw = Stopwatch()..start();
    await ch.invokeMethod('toAac', {'path': src.path, 'out': out.path, 'bitrate': 64000, 'rate': 44100});
    final probe = await ch.invokeMapMethod<String, dynamic>('probe', {'path': out.path});
    final ms = (probe?['durationMs'] as num?)?.toInt() ?? 0;
    final bytes = await out.length();
    final ok = (ms - 30000).abs() < 600 && bytes > 120000 && bytes < 330000;
    // ignore: avoid_print
    print('AUDIO_SLIM_RESULT ok=$ok durationMs=$ms bytes=$bytes srcBytes=${src.lengthSync()} took=${sw.elapsedMilliseconds}ms');
  } catch (e) {
    // ignore: avoid_print
    print('AUDIO_SLIM_RESULT ok=false error=$e');
  }
  await _videoCheck();
  await _pushCheck();
  await _liveCheck();
}

/// Going live (RootEncoder): camera preview with the overlay, streamed over RTMP to a
/// listener CI runs on the host (10.0.2.2), with the copy recorded on the phone.
Future<void> _liveCheck() async {
  final engine = LiveEngine();
  final events = <String>[];
  var connected = false;
  final sub = engine.events.listen((e) {
    events.add('${e['type']}');
    if (e['type'] == 'connected') connected = true;
  });
  try {
    final r = await engine.open();
    // The layers: imprint, tag and lower third animate in; a picture and an animated GIF; the
    // intro at the start and the outro before stopping (all drawn into the stream and the recording).
    final stage = LiveStage(engine);
    await stage.attach(r.portrait, const LiveOverlay(), const []);
    final dir = await LiveEngine.recordDir();
    final path = '${dir.path}/ci_live.mp4';
    await engine.start('rtmp://10.0.2.2:1935/live/test', path);
    var layers = 'ok';
    try {
      final introDone = stage.intro('CI check');
      await stage.apply(const LiveOverlay(name: 'Sheikh Test', topic: 'CI check', showTag: true, tag: 'Karatun Mako'));
      // Two frames: an orange square with a see-through middle, then a white square.
      final gifFrames = img.Image(width: 64, height: 64, numChannels: 4);
      img.fill(gifFrames, color: img.ColorRgba8(209, 118, 0, 255));
      img.fillRect(gifFrames, x1: 16, y1: 16, x2: 48, y2: 48, color: img.ColorRgba8(0, 0, 0, 0));
      final anim = img.Image(width: 64, height: 64, numChannels: 4);
      img.fill(anim, color: img.ColorRgba8(255, 255, 255, 255));
      gifFrames.addFrame(anim);
      final gif = img.encodeGif(gifFrames);
      await engine.layer('media_ci_gif', gif: gif, x: 70, y: 8, w: 15, h: 15 * 16 / 9, alpha: 1, z: 21);
      await engine.layerAnim('media_ci_gif', x: 60, ms: 800, ease: 'back');
      await introDone;
      await stage.apply(const LiveOverlay(name: 'Another Name', topic: '', showTag: false));
      await stage.playImprintLoop();
    } catch (e) {
      layers = 'failed:$e';
    }
    await Future<void>.delayed(const Duration(seconds: 4));
    try {
      await stage.outro();
      await stage.clearTitles();
    } catch (e) {
      layers = 'outroFailed:$e';
    }
    final out = await engine.stop();
    await engine.close();
    final ok = connected && out.bytes > 100000;
    // A copy of the recording is moved to the Gallery: the app's file goes only once the Gallery one is whole.
    var gallery = '';
    try {
      final moved = '${dir.path}/ci_move.mp4';
      await File(path).copy(moved);
      final m = await engine.toGallery(moved, 'CI live');
      final size = await engine.gallerySize('${m['uri']}');
      gallery = 'moved=${m['moved']} galleryBytes=$size sameSize=${size == out.bytes} appFileGone=${!File(moved).existsSync()}';
    } catch (e) {
      gallery = 'failed:$e';
    }
    // ignore: avoid_print
    print('LIVE_RESULT ok=$ok layers=$layers stageError=${stage.lastError} connected=$connected recordBytes=${out.bytes} recordHeight=${r.recordHeight} $gallery events=${events.toSet().join(',')}');
    await _restartCheck(path);
  } catch (e) {
    // ignore: avoid_print
    print('LIVE_RESULT ok=false error=$e events=${events.toSet().join(',')}');
  } finally {
    await sub.cancel();
  }
}

/// What the old upload form did to the phone when its card was scrolled away and back: the
/// encoder started and stopped again and again on a live recording. It must survive that,
/// then finish one real run.
Future<void> _restartCheck(String src) async {
  const ch = MethodChannel('alasad/video');
  final dir = await getTemporaryDirectory();
  var errors = <String>[];
  try {
    for (var i = 0; i < 6; i++) {
      final out = '${dir.path}/restart_$i.mp4';
      final run = ch.invokeMethod('slim', {'path': src, 'out': out, 'side': 480, 'bitrate': 600000, 'audioBitrate': 64000}).catchError((Object e) {
        errors.add('$e'.split('\n').first);
        return null;
      });
      await Future<void>.delayed(Duration(milliseconds: 300 + 150 * i));
      await ch.invokeMethod('cancel');
      await run;
    }
    final out = '${dir.path}/restart_final.mp4';
    await ch.invokeMethod('slim', {'path': src, 'out': out, 'side': 480, 'bitrate': 600000, 'audioBitrate': 64000});
    final bytes = File(out).existsSync() ? File(out).lengthSync() : 0;
    // ignore: avoid_print
    print('RESTART_RESULT ok=${bytes > 10000} finalBytes=$bytes cancelled=${errors.length}');
  } catch (e) {
    // ignore: avoid_print
    print('RESTART_RESULT ok=false error=$e');
  }
  // The foundation's imprint drawn into an uploaded video (the upload form's switch): a picture
  // from the result is kept as ci_imprint.jpg in the app's external folder for CI to show.
  try {
    final ext = await getExternalStorageDirectory();
    final out = '${dir.path}/imprint.mp4';
    final shape = await VideoUploader.probeFile(src);
    final art = (await rootBundle.load(imprintAsset((shape?['width'] as num?)?.toInt() ?? 0, (shape?['height'] as num?)?.toInt() ?? 0))).buffer.asUint8List();
    await ch.invokeMethod('slim', {'path': src, 'out': out, 'side': 480, 'bitrate': 600000, 'audioBitrate': 64000, 'imprint': art});
    final pic = await ch.invokeMapMethod<String, dynamic>('frame', {'path': out, 'out': '${ext!.path}/ci_imprint.jpg', 'atMs': 1000, 'maxSide': 960});
    final bytes = File(out).existsSync() ? File(out).lengthSync() : 0;
    // ignore: avoid_print
    print('IMPRINT_RESULT ok=${bytes > 10000 && pic != null} bytes=$bytes frame=${pic?['width']}x${pic?['height']}');
  } catch (e) {
    // ignore: avoid_print
    print('IMPRINT_RESULT ok=false error=$e');
  }
}

Future<void> _videoCheck() async {
  const ch = MethodChannel('alasad/video');
  try {
    final ext = await getExternalStorageDirectory();
    final src = File('${ext!.path}/src.mp4');
    for (var i = 0; i < 60 && !src.existsSync(); i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!src.existsSync()) throw 'no source video at ${src.path}';
    final dir = await getTemporaryDirectory();
    final out = File('${dir.path}/slim.mp4');
    final before = await ch.invokeMapMethod<String, dynamic>('probe', {'path': src.path});
    await ch.invokeMethod('keepAlive', {'title': 'Making the video smaller', 'text': 'check', 'progress': 0});
    var last = 0.0;
    ch.setMethodCallHandler((call) async {
      if (call.method == 'progress') last = (call.arguments as num).toDouble();
    });
    final sw = Stopwatch()..start();
    await ch.invokeMethod('slim', {'path': src.path, 'out': out.path, 'side': 480, 'bitrate': 600000, 'audioBitrate': 64000});
    final took = sw.elapsedMilliseconds;
    // ignore: avoid_print
    print('VIDEO_SERVICE_WINDOW_DONE');
    await Future<void>.delayed(const Duration(seconds: 3));
    await ch.invokeMethod('release');
    final p = await ch.invokeMapMethod<String, dynamic>('probe', {'path': out.path});
    final cover = File('${dir.path}/cover.jpg');
    final pic = await ch.invokeMapMethod<String, dynamic>('frame', {'path': out.path, 'out': cover.path, 'atMs': 2000, 'maxSide': 1280});
    final free = await ch.invokeMethod<num>('freeSpace', {'path': dir.path});
    final bytes = await out.length();
    final ms = (p?['durationMs'] as num?)?.toInt() ?? 0;
    final srcMs = (before?['durationMs'] as num?)?.toInt() ?? 0;
    final w = (p?['width'] as num?)?.toInt() ?? 0;
    final h = (p?['height'] as num?)?.toInt() ?? 0;
    final kbps = ms > 0 ? (bytes * 8 / ms).round() : 0;
    final ok =
        (ms - srcMs).abs() < 1000 &&
        (w < h ? w : h) == 480 &&
        p?['videoMime'] == 'video/avc' &&
        p?['audioMime'] == 'audio/mp4a-latm' &&
        p?['audioChannels'] == 1 &&
        kbps > 300 &&
        kbps < 1100 &&
        cover.existsSync() &&
        cover.lengthSync() > 1000 &&
        (free ?? 0) > 0;
    // ignore: avoid_print
    print(
      'VIDEO_SLIM_RESULT ok=$ok src=${before?['width']}x${before?['height']}@${before?['frameRate']} ${src.lengthSync()}B '
      'out=${w}x$h ${p?['videoMime']} ${p?['audioMime']} ch=${p?['audioChannels']} rate=${p?['audioRate']} fps=${p?['frameRate']} '
      'durationMs=$ms/$srcMs bytes=$bytes kbps=$kbps cover=${pic?['width']}x${pic?['height']} ${cover.existsSync() ? cover.lengthSync() : 0}B lastProgress=$last took=${took}ms',
    );
    await _playCheck(out);
  } catch (e) {
    // ignore: avoid_print
    print('VIDEO_SLIM_RESULT ok=false error=$e');
  }
}

/// Our video player (video_player on media3 1.11.2 in the Admin build) can play the converted file.
Future<void> _playCheck(File f) async {
  final c = VideoPlayerController.file(f);
  try {
    await c.initialize().timeout(const Duration(seconds: 20));
    await c.play();
    await Future<void>.delayed(const Duration(seconds: 3));
    final pos = c.value.position.inMilliseconds;
    // ignore: avoid_print
    print('VIDEO_PLAY_RESULT ok=${pos > 500 && !c.value.hasError} size=${c.value.size.width.toInt()}x${c.value.size.height.toInt()} positionMs=$pos');
  } catch (e) {
    // ignore: avoid_print
    print('VIDEO_PLAY_RESULT ok=false error=$e');
  } finally {
    await c.dispose();
  }
}

/// Admin alerts: can this app (package org.alasadfoundation.app.admin) get a
/// Firebase Cloud Messaging token with the app id it is built with?
Future<void> _pushCheck() async {
  const adminId = String.fromEnvironment('FIREBASE_ADMIN_ANDROID_APP_ID');
  if (!AdminPush.configured) {
    // ignore: avoid_print
    print('ADMIN_PUSH_RESULT ok=skipped reason=not_configured');
    return;
  }
  try {
    await Firebase.initializeApp(
      options: FirebaseOptions(apiKey: AppConfig.androidApiKey, appId: adminId.isNotEmpty ? adminId : AppConfig.androidAppId, messagingSenderId: AppConfig.senderId, projectId: AppConfig.projectId),
    );
    // ignore: deprecated_member_use
    final token = await FirebaseMessaging.instance.getToken().timeout(const Duration(seconds: 60));
    // ignore: avoid_print
    print('ADMIN_PUSH_RESULT ok=${(token ?? '').length > 20} ownAppId=${adminId.isNotEmpty} tokenLength=${token?.length ?? 0}');
  } catch (e) {
    // ignore: avoid_print
    print('ADMIN_PUSH_RESULT ok=false ownAppId=${adminId.isNotEmpty} error=$e');
  }
}
