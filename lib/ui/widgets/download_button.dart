import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';

import '../../data/video_file.dart';
import '../../services/downloads.dart';
import '../format.dart';
import '../app_scope.dart';
import 'kit.dart';
import '../theme.dart';

/// Round download button with progress, matching the website's circular
/// download icon. Shows a tick once the item is saved on the phone.
class DownloadButton extends StatelessWidget {
  const DownloadButton({super.key, required this.saveKey, required this.onStart, this.size = 34, this.label, this.light = false});

  final String saveKey;
  final VoidCallback onStart;
  final double size;

  /// When set, renders a wide pill button (e.g. "DOWNLOAD MP3").
  final String? label;

  /// Pill drawn for a dark background.
  final bool light;

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final state = downloads.stateOf(saveKey);
        final p = downloads.progressOf(saveKey);
        final busy = state == DownloadState.queued || state == DownloadState.running;
        VoidCallback? onTap;
        switch (state) {
          case DownloadState.done:
            onTap = () => _confirmRemove(context, downloads);
          case DownloadState.queued:
          case DownloadState.running:
            onTap = () => downloads.cancel(saveKey);
          case DownloadState.failed:
          case DownloadState.none:
            onTap = () {
              onStart();
              if (downloads.wifiOnly) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Will download when you are on Wi-Fi.')));
              }
            };
        }
        final icon = switch (state) {
          DownloadState.done => Icons.download_done_rounded,
          DownloadState.failed => Icons.refresh_rounded,
          _ => Icons.download_rounded,
        };
        final color = state == DownloadState.done ? Brand.gold : (state == DownloadState.failed ? Colors.redAccent : Brand.lightGray);

        if (label != null) {
          final text = switch (state) {
            DownloadState.done => 'SAVED OFFLINE',
            DownloadState.queued || DownloadState.running => 'DOWNLOADING ${(p * 100).round()}%',
            DownloadState.failed => 'RETRY DOWNLOAD',
            DownloadState.none => label!,
          };
          return OutlinedButton.icon(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: light ? Colors.white : Brand.brownDark,
              side: BorderSide(color: state == DownloadState.done ? Brand.gold : (light ? Colors.white.withValues(alpha: 0.35) : const Color(0xFFE5E7EB))),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            ),
            icon: busy
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, value: state == DownloadState.queued ? null : p, color: Brand.gold),
                  )
                : Icon(icon, size: 18, color: state == DownloadState.done ? Brand.gold : (light ? Colors.white : Brand.brownDark)),
            label: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
          );
        }

        return InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFF3F4F6)),
              color: Colors.white,
            ),
            child: busy
                ? Padding(
                    padding: const EdgeInsets.all(7),
                    child: CircularProgressIndicator(strokeWidth: 2.2, value: state == DownloadState.queued ? null : p, color: Brand.gold, backgroundColor: const Color(0xFFF3F4F6)),
                  )
                : Icon(icon, size: size * 0.47, color: color),
          ),
        );
      },
    );
  }

  Future<void> _confirmRemove(BuildContext context, Downloads downloads) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove download?'),
        content: const Text('It will no longer open offline. You can download it again anytime.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await downloads.remove(saveKey);
  }
}

/// Download pill for the dark header (website: SecondaryAction). Tap again to cancel a running download.
class DownloadAction extends StatelessWidget {
  const DownloadAction({super.key, required this.saveKey, required this.onStart, this.label = 'Download'});
  final String saveKey;
  final VoidCallback onStart;
  final String label;

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final state = downloads.stateOf(saveKey);
        final p = downloads.progressOf(saveKey);
        return SecondaryAction(
          label: switch (state) {
            DownloadState.done => 'Saved offline',
            DownloadState.running => 'Saving ${(p * 100).round()}%',
            DownloadState.queued => 'Waiting…',
            DownloadState.failed => 'Try again',
            DownloadState.none => label,
          },
          icon: switch (state) {
            DownloadState.done => Icons.download_done_rounded,
            DownloadState.running || DownloadState.queued => Icons.close_rounded,
            _ => Icons.download_rounded,
          },
          active: state == DownloadState.done,
          onTap: switch (state) {
            DownloadState.done => null,
            DownloadState.running || DownloadState.queued => () => downloads.cancel(saveKey),
            _ => onStart,
          },
        );
      },
    );
  }
}

/// Header button that saves an uploaded video for offline watching. The size
/// is on the button, so people know how big it is before they tap.
class VideoDownloadAction extends StatelessWidget {
  const VideoDownloadAction({super.key, required this.collection, required this.item, required this.file, this.thumbnail, this.light = false});

  /// Sand pill for white cards (the strip under the player).
  final bool light;
  final String collection;
  final Map<String, dynamic> item;
  final VideoFile file;
  final String? thumbnail;

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    final key = Downloads.key(SavedKind.video, '${item['id']}');
    if (light) {
      return ListenableBuilder(
        listenable: downloads,
        builder: (context, _) {
          final state = downloads.stateOf(key);
          final p = downloads.progressOf(key);
          final label = switch (state) {
            DownloadState.done => 'Saved offline',
            DownloadState.running => 'Saving ${(p * 100).round()}%',
            DownloadState.queued => 'Waiting…',
            DownloadState.failed => 'Try again',
            DownloadState.none => file.size > 0 ? '${tr('Download')} · ${formatBytes(file.size)}' : 'Download',
          };
          return Align(
            alignment: Alignment.centerLeft,
            child: Material(
              color: state == DownloadState.done ? Brand.brownDark : Brand.sand,
              borderRadius: BorderRadius.circular(30),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: switch (state) {
                  DownloadState.done => null,
                  DownloadState.running || DownloadState.queued => () => downloads.cancel(key),
                  _ => () => downloads.downloadVideo(collection, item, thumbnail: thumbnail),
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        state == DownloadState.done ? Icons.download_done_rounded : (state == DownloadState.running || state == DownloadState.queued ? Icons.close_rounded : Icons.download_rounded),
                        size: 17,
                        color: state == DownloadState.done ? Colors.white : Brand.brownDark,
                      ),
                      const SizedBox(width: 7),
                      Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: state == DownloadState.done ? Colors.white : Brand.brownDark)),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    }
    return DownloadAction(
      saveKey: key,
      label: file.size > 0 ? 'Download video · ${formatBytes(file.size)}' : 'Download video',
      onStart: () => downloads.downloadVideo(collection, item, thumbnail: thumbnail),
    );
  }
}
