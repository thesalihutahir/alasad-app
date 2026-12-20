import 'package:material_ui/material_ui.dart';

import '../../services/downloads.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/download_button.dart';
import '../widgets/media_row.dart';
import 'audio_play_screen.dart';
import 'ebooks_screen.dart';
import 'podcast_play_screen.dart';

/// Everything saved on the phone: audios, podcast audio and eBooks.
/// Works with no internet.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  String _tab = 'All';

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final downloads = scope.downloads;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final all = downloads.saved;
        final items = switch (_tab) {
          'Audios' => all.where((s) => s.kind == SavedKind.audio).toList(),
          'Podcasts' => all.where((s) => s.kind == SavedKind.podcast).toList(),
          'eBooks' => all.where((s) => s.kind == SavedKind.ebook).toList(),
          _ => all,
        };
        final audios = [for (final s in items) if (s.isAudio) s.audio];
        return SitePage(children: [
          const DarkHero(
            image: 'assets/images/heroes/media-overview-hero.webp',
            badge: 'On this phone',
            badgeIcon: Icons.download_done_rounded,
            title: 'My Downloads',
            subtitle: 'Listen and read with no internet.',
            height: 200,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: Row(children: [
              Expanded(
                child: Text('${all.length} saved  ·  ${formatBytes(downloads.totalBytes)}',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark, fontSize: 15)),
              ),
              if (downloads.activeCount > 0) Text('${downloads.activeCount} downloading', style: const TextStyle(color: Brand.gold, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SwitchListTile(
              value: downloads.wifiOnly,
              onChanged: downloads.setWifiOnly,
              activeThumbColor: Brand.gold,
              title: const Text('Download on Wi-Fi only', style: TextStyle(fontSize: 14, color: Brand.brownDark)),
              subtitle: const Text('Saves mobile data', style: TextStyle(fontSize: 12, color: Brand.gray)),
            ),
          ),
          const SizedBox(height: 12),
          FilterPills(options: const ['All', 'Audios', 'Podcasts', 'eBooks'], selected: _tab, onSelected: (v) => setState(() => _tab = v), label: null),
          const SizedBox(height: 20),
          if (audios.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder(), minimumSize: const Size.fromHeight(46)),
                onPressed: () => scope.player.playQueue(audios, 0),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Play all saved audio', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Column(children: [
                const Icon(Icons.download_for_offline_outlined, size: 48, color: Brand.lightGray),
                const SizedBox(height: 12),
                Text('Nothing saved yet', style: agencyStyle(22, color: Brand.gray)),
                const SizedBox(height: 6),
                const Text('Tap the download button on any audio, podcast or eBook to keep it on your phone.',
                    textAlign: TextAlign.center, style: TextStyle(color: Brand.lightGray, fontSize: 13, height: 1.5)),
                const SizedBox(height: 20),
                OutlinedButton(onPressed: () => go(context, '/media'), child: const Text('Browse Media')),
              ]),
            )
          else
            for (final s in items)
              MediaRow(
                title: s.title,
                image: s.kind == SavedKind.ebook ? '${s.data['coverUrl'] ?? ''}' : s.audio.coverUrl,
                tag: switch (s.kind) { SavedKind.audio => 'Audio', SavedKind.podcast => 'Podcast', SavedKind.ebook => 'eBook' },
                size: formatBytes(s.bytes),
                date: slashDate(s.savedAt),
                subtitle: s.kind == SavedKind.ebook ? '${s.data['author'] ?? ''}' : s.audio.speaker,
                onTap: () {
                  switch (s.kind) {
                    case SavedKind.audio:
                      push(context, AudioPlayScreen(id: s.id, queue: audios));
                    case SavedKind.podcast:
                      push(context, PodcastPlayScreen(id: s.id));
                    case SavedKind.ebook:
                      push(context, EbookScreen(id: s.id));
                  }
                },
                trailing: DownloadButton(saveKey: Downloads.key(s.kind, s.id), onStart: () {}),
              ),
          if (all.isNotEmpty) ...[
            const SizedBox(height: 24),
            Center(
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Remove all downloads?'),
                      content: Text('This frees ${formatBytes(downloads.totalBytes)}. You can download them again anytime.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove all')),
                      ],
                    ),
                  );
                  if (ok == true) await downloads.removeAll();
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove all downloads'),
              ),
            ),
          ],
          const SizedBox(height: 32),
        ]);
      },
    );
  }
}
