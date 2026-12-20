import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/audio_tile.dart';

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final saved = downloads.saved;
        final items = [for (final s in saved) s.audio];
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Brand.line)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${saved.length} saved  ·  ${formatBytes(downloads.totalBytes)}', style: text.titleMedium),
                  if (downloads.activeCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('${downloads.activeCount} downloading', style: text.bodySmall?.copyWith(color: Brand.gold)),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: Brand.gold,
                    title: Text('Download on Wi-Fi only', style: text.bodyMedium?.copyWith(color: Brand.brownDark)),
                    subtitle: Text('Saves your mobile data', style: text.bodySmall),
                    value: downloads.wifiOnly,
                    onChanged: downloads.setWifiOnly,
                  ),
                  if (saved.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Remove all downloads?'),
                              content: Text('This frees ${formatBytes(downloads.totalBytes)}. You can download them again anytime.'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove all')),
                              ],
                            ),
                          );
                          if (ok == true) await downloads.removeAll();
                        },
                        child: const Text('Remove all'),
                      ),
                    ),
                ],
              ),
            ),
            if (saved.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 48, 32, 0),
                child: Column(
                  children: [
                    const Icon(Icons.download_for_offline_outlined, size: 48, color: Brand.gold),
                    const SizedBox(height: 12),
                    Text('Nothing saved yet', style: text.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                      'Tap the download icon next to any audio to listen without internet.',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium,
                    ),
                  ],
                ),
              )
            else
              for (var i = 0; i < items.length; i++) ...[
                AudioTile(audio: items[i], queue: items, index: i),
                if (i < items.length - 1) const Divider(indent: 82),
              ],
          ],
        );
      },
    );
  }
}
