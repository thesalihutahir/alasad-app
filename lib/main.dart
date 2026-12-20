import 'package:background_downloader/background_downloader.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'data/firestore_rest.dart';
import 'services/catalog.dart';
import 'services/downloads.dart';
import 'services/player.dart';
import 'ui/app_scope.dart';
import 'ui/screens/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'org.alasadfoundation.app.audio',
    androidNotificationChannelName: 'Audio playback',
    androidNotificationOngoing: true,
  );

  final api = FirestoreRest(projectId: AppConfig.projectId, apiKey: AppConfig.apiKey);
  final catalog = Catalog(api);
  final downloads = Downloads(api);
  await downloads.init();
  final player = Player(api, downloads);
  catalog.load();

  // Android 13+ asks before showing download notifications. Downloads work either way.
  FileDownloader().permissions.request(PermissionType.notifications);

  runApp(AlAsadApp(catalog: catalog, downloads: downloads, player: player));
}

class AlAsadApp extends StatelessWidget {
  const AlAsadApp({super.key, required this.catalog, required this.downloads, required this.player});

  final Catalog catalog;
  final Downloads downloads;
  final Player player;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      catalog: catalog,
      downloads: downloads,
      player: player,
      child: MaterialApp(
        title: 'Al-Asad',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const HomeShell(),
      ),
    );
  }
}
