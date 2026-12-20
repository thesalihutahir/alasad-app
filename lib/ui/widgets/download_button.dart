import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../services/downloads.dart';
import '../app_scope.dart';
import '../theme.dart';

class DownloadButton extends StatelessWidget {
  const DownloadButton({super.key, required this.audio});

  final AudioItem audio;

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final state = downloads.stateOf(audio.id);
        switch (state) {
          case DownloadState.done:
            return IconButton(
              tooltip: 'Saved offline. Tap to remove.',
              icon: const Icon(Icons.download_done_rounded, color: Brand.gold),
              onPressed: () => _confirmRemove(context, downloads),
            );
          case DownloadState.queued:
          case DownloadState.running:
            final p = downloads.progressOf(audio.id);
            return IconButton(
              tooltip: 'Cancel download',
              onPressed: () => downloads.cancel(audio.id),
              icon: SizedBox(
                width: 24,
                height: 24,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: state == DownloadState.queued ? null : p,
                      strokeWidth: 2.5,
                      color: Brand.gold,
                      backgroundColor: Brand.line,
                    ),
                    const Icon(Icons.close_rounded, size: 12, color: Brand.brown),
                  ],
                ),
              ),
            );
          case DownloadState.failed:
            return IconButton(
              tooltip: 'Download failed. Try again.',
              icon: const Icon(Icons.refresh_rounded, color: Colors.redAccent),
              onPressed: () => downloads.download(audio),
            );
          case DownloadState.none:
            return IconButton(
              tooltip: 'Download for offline',
              icon: const Icon(Icons.download_rounded, color: Brand.muted),
              onPressed: () {
                downloads.download(audio);
                if (downloads.wifiOnly) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Will download when you are on Wi-Fi.')),
                  );
                }
              },
            );
        }
      },
    );
  }

  Future<void> _confirmRemove(BuildContext context, Downloads downloads) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove download?'),
        content: const Text('It will no longer play offline. You can download it again anytime.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await downloads.remove(audio.id);
  }
}
