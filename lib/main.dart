import 'package:background_downloader/background_downloader.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'data/content.dart';
import 'data/firestore_rest.dart';
import 'services/downloads.dart';
import 'services/player.dart';
import 'services/push.dart';
import 'ui/app_scope.dart';
import 'ui/shell.dart';
import 'ui/widgets/lion.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'org.alasadfoundation.app.audio',
    androidNotificationChannelName: 'Audio playback',
    androidNotificationOngoing: true,
    androidNotificationIcon: 'drawable/ic_notification',
  );

  final api = FirestoreRest(projectId: AppConfig.projectId, apiKey: AppConfig.apiKey);
  final content = ContentStore(api);
  await content.init();
  // Start loading while the splash plays.
  content.loadAll(const ['audios', 'audio_series', 'videos', 'podcasts', 'ebooks', 'articles', 'news', 'programs', 'events']);
  content.loadDoc('general_settings/homepage');
  final downloads = Downloads(api);
  await downloads.init();
  final player = Player(api, downloads);

  runApp(AlAsadApp(content: content, downloads: downloads, player: player));

  // Android 13+ asks before showing notifications (downloads, pushes).
  // Asked after the app is on screen so the prompt never holds up start-up.
  await FileDownloader().permissions.request(PermissionType.notifications);
  Push.instance.init();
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
      child: MaterialApp(title: 'Al-Asad', debugShowCheckedModeBanner: false, theme: buildTheme(), home: const _Root()),
    );
  }
}

/// Shows the animated splash once, then the app with a soft fade.
class _Root extends StatefulWidget {
  const _Root();
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _splash = true;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      child: _splash ? SplashScreen(key: const ValueKey('splash'), onDone: () => setState(() => _splash = false)) : const AppShell(key: ValueKey('app')),
    );
  }
}
