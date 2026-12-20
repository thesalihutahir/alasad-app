import 'package:material_ui/material_ui.dart';

import '../widgets/mini_player.dart';
import 'downloads_screen.dart';
import 'library_screen.dart';
import 'series_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static const _titles = ['Audios', 'Series', 'Downloads'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Image.asset('assets/images/logo.png', height: 26),
            const SizedBox(height: 6),
            Text(_titles[_tab], style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
      ),
      body: IndexedStack(
        index: _tab,
        children: const [LibraryScreen(), SeriesScreen(), DownloadsScreen()],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.headphones_outlined), selectedIcon: Icon(Icons.headphones_rounded), label: 'Audios'),
              NavigationDestination(icon: Icon(Icons.library_music_outlined), selectedIcon: Icon(Icons.library_music_rounded), label: 'Series'),
              NavigationDestination(icon: Icon(Icons.download_for_offline_outlined), selectedIcon: Icon(Icons.download_for_offline_rounded), label: 'Downloads'),
            ],
          ),
        ],
      ),
    );
  }
}
