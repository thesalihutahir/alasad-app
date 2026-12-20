import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import 'screens/audios_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/ebooks_screen.dart';
import 'screens/gallery_screen.dart';
import 'screens/home_screen.dart';
import 'screens/media_screen.dart';
import 'screens/placeholder_screen.dart';
import 'screens/podcasts_screen.dart';
import 'screens/search_screen.dart';
import 'screens/videos_screen.dart';

/// Opens the screen for a website path, so links read like the website's.
void go(BuildContext context, String path) {
  if (path == '/') return goHome(context);
  final Widget? page = switch (path) {
    '/media' => const MediaScreen(),
    '/media/audios' => const AudiosScreen(),
    '/media/audios/series' => const AudioSeriesListScreen(),
    '/media/podcasts' => const PodcastsScreen(),
    '/media/podcasts/shows' => const PodcastShowsScreen(),
    '/media/videos' => const VideosScreen(),
    '/media/videos/playlists' => const VideoPlaylistsScreen(),
    '/media/ebooks' => const EbooksScreen(),
    '/media/gallery' => const GalleryScreen(),
    '/downloads' => const DownloadsScreen(),
    '/search' => const SearchScreen(),
    _ => null,
  };
  push(context, page ?? PlaceholderScreen(path: path));
}

void push(BuildContext context, Widget page) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

void goHome(BuildContext context) {
  final nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.popUntil((r) => r.isFirst);
  } else {
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
  }
}

Future<void> openExternal(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<void> openOnWebsite(String path) => openExternal('${AppConfig.siteUrl}$path');
