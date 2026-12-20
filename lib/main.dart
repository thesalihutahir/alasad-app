import 'package:background_downloader/background_downloader.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'data/content.dart';
import 'data/firestore_rest.dart';
import 'services/downloads.dart';
import 'services/player.dart';
import 'ui/app_scope.dart';
import 'ui/screens/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'org.alasadfoundation.app.audio',
    androidNotificationChannelName: 'Audio playback',
    androidNotificationOngoing: true,
    androidNotificationIcon: 'mipmap/ic_launcher',
  );

  final api = FirestoreRest(projectId: AppConfig.projectId, apiKey: AppConfig.apiKey);
  final content = ContentStore(api);
  await content.init();
  final downloads = Downloads(api);
  await downloads.init();
  final player = Player(api, downloads);

  // Android 13+ asks before showing notifications (player and downloads).
  FileDownloader().permissions.request(PermissionType.notifications);

  runApp(AlAsadApp(content: content, downloads: downloads, player: player));
}

class AlAsadApp extends StatelessWidget {
  const AlAsadApp({super.key, required this.content, required this.downloads, required this.player});

  final ContentStore content;
  final Downloads downloads;
  final Player player;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      content: content,
      downloads: downloads,
      player: player,
      child: MaterialApp(
        title: 'Al-Asad',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const HomeScreen(),
      ),
    );
  }
}
