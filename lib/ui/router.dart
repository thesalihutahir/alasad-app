import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import 'screens/audios_screen.dart';
import 'screens/video_screen.dart';
import 'screens/podcast_play_screen.dart';
import 'screens/audio_play_screen.dart';
import 'screens/about_screens.dart';
import 'screens/blogs_screen.dart';
import 'screens/involve_screens.dart';
import 'screens/downloads_screen.dart';
import 'screens/events_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/programs_screen.dart';
import 'screens/ebooks_screen.dart';
import 'screens/gallery_screen.dart';
import 'screens/live_screen.dart';
import 'screens/media_screen.dart';
import 'screens/placeholder_screen.dart';
import 'screens/podcasts_screen.dart';
import 'screens/search_screen.dart';
import 'shell.dart';
import 'screens/videos_screen.dart';

/// Opens the screen for a website path, so links read like the website's.
void go(BuildContext context, String path) {
  if (path == '/') return goHome(context);
  final shell = AppShell.maybeOf(context);
  if (shell != null) {
    final tab = switch (path) {
      '/media' => 1,
      '/downloads' => 2,
      '/more' => 3,
      _ => -1,
    };
    if (tab >= 0) return shell.select(tab, toRoot: true);
  }
  final uri = Uri.parse(path);
  final seg = uri.pathSegments;
  if (seg.length == 3 && seg[0] == 'blogs' && seg[1] == 'read') {
    final t = uri.queryParameters['type'];
    return push(context, BlogReadScreen(id: seg[2], kind: t == null ? null : BlogKind.fromType(t)));
  }
  // Detail pages, using the website's own paths (links from pushes and the site).
  if (seg.length >= 3 && seg[0] == 'media') {
    final id = seg.last;
    final Widget? detail = switch ((seg[1], seg[2])) {
      ('audios', 'play') => AudioPlayScreen(id: id),
      ('audios', 'series') => AudioSeriesScreen(id: id),
      ('podcasts', 'play') => PodcastPlayScreen(id: id, start: int.tryParse(uri.queryParameters['t'] ?? '') ?? 0),
      ('podcasts', 'shows') => PodcastShowScreen(id: id),
      ('videos', 'playlists') => VideoPlaylistScreen(id: id),
      ('ebooks', 'read') => EbookScreen(id: id),
      ('ebooks', 'collections') => EbookCollectionScreen(id: id),
      ('gallery', 'albums') => AlbumScreen(id: id),
      _ => null,
    };
    if (detail != null && seg.length == 4) return detail is AudioPlayScreen ? pushFull(context, detail) : push(context, detail);
  }
  if (seg.length == 3 && seg[0] == 'media' && seg[1] == 'videos' && seg[2] != 'playlists') return push(context, VideoScreen(id: seg[2], start: int.tryParse(uri.queryParameters['t'] ?? '') ?? 0));
  if (seg.length == 3 && seg[0] == 'get-involved' && seg[1] == 'donate') {
    openOnWebsite(path);
    return;
  }
  if (seg.length == 2 && seg[0] == 'programs') {
    final pillar = Pillar.fromSlug(seg[1]);
    return push(context, pillar != null ? PillarScreen(pillar: pillar) : ProgramScreen(id: seg[1]));
  }
  final Widget? page = switch (uri.path) {
    '/media' => const MediaScreen(),
    '/media/audios' => const AudiosScreen(),
    '/media/audios/series' => const AudioSeriesListScreen(),
    '/media/podcasts' => const PodcastsScreen(),
    '/media/podcasts/shows' => const PodcastShowsScreen(),
    '/media/videos' => const VideosScreen(),
    '/media/videos/playlists' => const VideoPlaylistsScreen(),
    '/media/ebooks' => const EbooksScreen(),
    '/media/ebooks/collections' => const EbookCollectionsScreen(),
    '/media/gallery' => const GalleryScreen(),
    '/media/gallery/albums' => const AlbumsScreen(),
    '/downloads' => const DownloadsScreen(),
    '/search' => const SearchScreen(),
    '/blogs' => const BlogsScreen(),
    '/programs' => const ProgramsScreen(),
    '/events' => const EventsScreen(),
    '/notifications' => const NotificationsScreen(),
    '/live' => const LiveScreen(),
    '/about' => const AboutScreen(),
    '/faq' => const FaqScreen(),
    '/terms-and-policies' => const TermsScreen(),
    '/contact' => const ContactScreen(),
    '/get-involved' => const GetInvolvedScreen(),
    '/get-involved/volunteer' => const VolunteerScreen(),
    '/get-involved/partner-with-us' => const PartnerScreen(),
    '/get-involved/donate' => const DonateScreen(),
    '/blogs/articles' => const BlogListScreen(kind: BlogKind.article),
    '/blogs/updates' => const BlogListScreen(kind: BlogKind.news),
    '/blogs/research-and-publications' => const BlogListScreen(kind: BlogKind.research),
    _ => null,
  };
  push(context, page ?? PlaceholderScreen(path: path));
}

void push(BuildContext context, Widget page) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

/// Replaces the current page (e.g. one video to the next) so Back doesn't walk through every item.
void pushReplace(BuildContext context, Widget page) {
  Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => page));
}

/// Opens a page over the whole app, hiding the nav bar (player, reader, photos).
void pushFull(BuildContext context, Widget page) {
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => page));
}

void goHome(BuildContext context) {
  final shell = AppShell.maybeOf(context);
  if (shell != null) return shell.select(0, toRoot: true);
  Navigator.of(context).popUntil((r) => r.isFirst);
}

Future<void> openExternal(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Opens a website page in a browser tab inside the app. A tab (not the
/// browser app) so links the app claims don't bounce straight back into it.
Future<void> openOnWebsite(String path) async {
  final uri = Uri.parse('${AppConfig.siteUrl}$path');
  if (!await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) await launchUrl(uri, mode: LaunchMode.externalApplication);
}
