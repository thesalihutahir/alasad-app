// Plays a generated tone through the app's own Player on a real Android
// emulator, so CI can check that the lock-screen / notification controls appear.
import 'dart:io';
import 'dart:typed_data';

import 'package:alasad_app/data/firestore_rest.dart';
import 'package:alasad_app/data/models.dart';
import 'package:alasad_app/services/downloads.dart';
import 'package:alasad_app/services/player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';

Uint8List _tone(int seconds) {
  const rate = 8000;
  final n = rate * seconds;
  final b = ByteData(44 + n);
  void str(int o, String s) => s.codeUnits.asMap().forEach((i, c) => b.setUint8(o + i, c));
  str(0, 'RIFF');
  b.setUint32(4, 36 + n, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate, Endian.little);
  b.setUint16(32, 1, Endian.little);
  b.setUint16(34, 8, Endian.little);
  str(36, 'data');
  b.setUint32(40, n, Endian.little);
  for (var i = 0; i < n; i++) {
    b.setUint8(44 + i, (i ~/ 10).isEven ? 140 : 116);
  }
  return b.buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('audio playback shows media controls', (tester) async {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'org.alasadfoundation.app.audio',
      androidNotificationChannelName: 'Audio playback',
      androidNotificationOngoing: true,
      androidNotificationIcon: 'drawable/ic_notification',
    );
    final api = FirestoreRest(projectId: '', apiKey: '');
    final downloads = Downloads(api);
    await downloads.init();
    final player = Player(api, downloads);

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/tone.wav')..writeAsBytesSync(_tone(150));
    final item = AudioItem(id: 'ci-tone', title: 'CI media check', speaker: 'Al-Asad', audioUrl: file.uri.toString());
    await player.playQueue([item], 0);

    // Keep playing while the CI script inspects the notification shade.
    for (var i = 0; i < 120; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    expect(player.error, isNull);
    expect(player.player.playing, isTrue);
    await player.player.stop();
  });
}
