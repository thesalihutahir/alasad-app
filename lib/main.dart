import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:background_downloader/background_downloader.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'data/content.dart';
import 'data/firestore_rest.dart';
import 'services/audio_handler.dart';
import 'services/downloads.dart';
import 'services/crash_report.dart';
import 'services/pip.dart';
import 'services/video_cover.dart';
import 'services/player.dart';
import 'l10n/lang.dart';
import 'services/links.dart';
import 'services/push.dart';
import 'ui/app_scope.dart';
import 'ui/shell.dart';
import 'ui/widgets/lion.dart';
import 'ui/theme.dart';

Future<void> main() => runAef();

/// Starts the app. [seed] lets a preview fill in sample content (never used by the real app).
Future<void> runAef({void Function(ContentStore content)? seed}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final audio = AudioPlayer();
  await AefAudioHandler.start(audio);

  final api = FirestoreRest(projectId: AppConfig.projectId, apiKey: AppConfig.apiKey);
  final content = ContentStore(api);
  await content.init();
  seed?.call(content);
  // Start loading while the splash plays.
  if (seed == null) content.loadAll(const ['audios', 'audio_series', 'videos', 'podcasts', 'ebooks', 'articles', 'news', 'programs', 'events']);
  if (seed == null) content.loadDoc('general_settings/homepage');
  final downloads = Downloads(api);
  await downloads.init();
  final player = Player(api, downloads, audio);

  await Lang.load();
  Pip.init();
  await CrashReport.init();
  VideoCovers.localVideo = (id) => downloads.localPath(Downloads.key(SavedKind.video, id));
  await VideoCovers.init();
  runApp(AlAsadApp(content: content, downloads: downloads, player: player));

  // Android 13+ asks before showing notifications (downloads, pushes).
  // Asked after the app is on screen so the prompt never holds up start-up.
  if (!kIsWeb) await FileDownloader().permissions.request(PermissionType.notifications);
  Push.instance.init();
  Links.init();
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
      // A new menu language rebuilds every screen (and turns the layout for Arabic).
      child: ValueListenableBuilder<AppLang>(
        valueListenable: Lang.current,
        builder: (context, lang, _) => MaterialApp(
          title: 'Al-Asad',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          builder: (context, child) => Directionality(
            textDirection: lang == AppLang.ar ? TextDirection.rtl : TextDirection.ltr,
            child: KeyedSubtree(key: ValueKey(lang), child: PipHost(child: child ?? const SizedBox())),
          ),
          home: const _Root(),
        ),
      ),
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
  // Static so changing the language later doesn't replay the splash.
  static bool _splash = true;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      child: _splash ? SplashScreen(key: const ValueKey('splash'), onDone: () => setState(() => _splash = false)) : const AppShell(key: ValueKey('app')),
    );
  }
}
