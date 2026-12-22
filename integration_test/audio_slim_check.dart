// Runs the Admin app's audio slimmer (alasad/audio, Android MediaCodec) on an
// emulator: a 30 s stereo 48 kHz tone must come out as mono AAC .m4a of the same
// length at about 64 kbps. CI reads the AUDIO_SLIM_RESULT line from logcat.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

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
}
