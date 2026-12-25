import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../../data/models.dart';
import '../../services/downloads.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../widgets/media_row.dart';
import '../theme.dart';
import '../widgets/smart_text.dart';
import 'audio_play_screen.dart';
import 'ebooks_screen.dart';
import 'podcast_play_screen.dart';
import 'video_screen.dart';

/// Downloads tab: everything saved on the phone, grouped by type or as one
/// filtered list. Works with no internet.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

enum _Sort { newest, oldest, name, size }

class _DownloadsScreenState extends State<DownloadsScreen> {
  bool _byType = true;
  SavedKind? _filter;
  _Sort _sort = _Sort.newest;

  static const _kindLabel = {SavedKind.audio: 'Audios', SavedKind.podcast: 'Podcasts', SavedKind.ebook: 'eBooks', SavedKind.video: 'Videos'};
  static const _kindIcon = {SavedKind.audio: Icons.headphones_outlined, SavedKind.podcast: Icons.mic_none_rounded, SavedKind.ebook: Icons.menu_book_outlined, SavedKind.video: Icons.smart_display_outlined};
  static const _kindColor = {SavedKind.audio: Brand.gold, SavedKind.podcast: Color(0xFFE0A24F), SavedKind.ebook: Brand.beige, SavedKind.video: Brand.brown};

  void _open(SavedItem s, List<SavedItem> all) {
    final downloads = AppScope.of(context).downloads;
    if (s.kind == SavedKind.ebook) {
      pushFull(context, ReaderScreen(title: s.title, path: downloads.localPath(Downloads.key(s.kind, s.id)), url: '${s.data['fileUrl'] ?? ''}', bookId: s.id));
      return;
    }
    if (s.kind == SavedKind.video) {
      final col = '${s.data['collection'] ?? 'videos'}';
      push(context, col == 'podcasts' ? PodcastPlayScreen(id: s.id) : VideoScreen(id: s.id));
      return;
    }
    final queue = [
      for (final x in all)
        if (x.kind == s.kind) x.audio,
    ];
    pushFull(context, AudioPlayScreen(id: s.id, queue: queue, item: s.audio));
  }

  Future<void> _remove(SavedItem s) async {
    final downloads = AppScope.of(context).downloads;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove download?'),
        content: Text('"${s.title}" will no longer open offline. You can download it again anytime.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await downloads.remove(Downloads.key(s.kind, s.id));
  }

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final all = downloads.saved;
        int bytesOf(SavedKind k) => all.where((s) => s.kind == k).fold(0, (n, s) => n + s.bytes);
        return SitePage(
          header: false,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ON THIS PHONE',
                          style: TextStyle(color: Brand.gold, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 2),
                        ),
                        Text('Downloads', style: agencyStyle(36, height: 1.0)),
                      ],
                    ),
                  ),
                  if (all.isNotEmpty)
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_horiz_rounded, color: Brand.brownDark),
                      onSelected: (_) async {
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
                      itemBuilder: (_) => const [PopupMenuItem(value: 'clear', child: Text('Remove all downloads'))],
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(24)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatBytes(downloads.totalBytes),
                                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                downloads.activeCount > 0 ? '${all.length} files · ${downloads.activeCount} downloading' : 'used by ${all.length} files · plays with no internet',
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => downloads.setWifiOnly(!downloads.wifiOnly),
                          child: Row(
                            children: [
                              Icon(downloads.wifiOnly ? Icons.wifi_rounded : Icons.signal_cellular_alt_rounded, size: 17, color: Colors.white70),
                              const SizedBox(width: 6),
                              Text(downloads.wifiOnly ? 'Wi-Fi only' : 'Any network', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        height: 8,
                        child: Row(
                          children: [
                            for (final k in SavedKind.values)
                              if (bytesOf(k) > 0)
                                Expanded(
                                  flex: (bytesOf(k) / 1024).ceil(),
                                  child: ColoredBox(color: _kindColor[k]!),
                                ),
                            if (downloads.totalBytes == 0) Expanded(child: ColoredBox(color: Colors.white.withValues(alpha: 0.15))),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        for (final k in SavedKind.values)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.circle, size: 8, color: _kindColor[k]),
                              const SizedBox(width: 5),
                              Text('${_kindLabel[k]} ${formatBytes(bytesOf(k))}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: Row(
                  children: [
                    for (final (label, v) in const [('By type', true), ('All files', false)])
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _byType = v),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(color: _byType == v ? Brand.brownDark : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                            alignment: Alignment.center,
                            child: Text(
                              label,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _byType == v ? Colors.white : Brand.muted),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (all.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 40, 32, 0),
                child: Column(
                  children: [
                    const Icon(Icons.download_for_offline_outlined, size: 52, color: Brand.lightGray),
                    const SizedBox(height: 12),
                    Text('Nothing saved yet', style: agencyStyle(24, color: Brand.gray)),
                    const SizedBox(height: 6),
                    const Text(
                      'Tap the download button on any audio, podcast or eBook to keep it on your phone.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Brand.lightGray, fontSize: 13, height: 1.5),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton(onPressed: () => go(context, '/media'), child: const Text('Browse Media')),
                  ],
                ),
              )
            else if (_byType)
              ..._grouped(all)
            else
              ..._flat(all),
          ],
        );
      },
    );
  }

  List<Widget> _grouped(List<SavedItem> all) {
    final out = <Widget>[];
    for (final k in SavedKind.values) {
      final items = all.where((s) => s.kind == k).toList();
      if (items.isEmpty) continue;
      out.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
          child: Row(
            children: [
              Icon(_kindIcon[k], color: Brand.gold, size: 20),
              const SizedBox(width: 8),
              Text(_kindLabel[k]!, style: agencyStyle(22)),
              const SizedBox(width: 6),
              Text('${items.length}', style: const TextStyle(fontSize: 12, color: Brand.muted)),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() {
                  _byType = false;
                  _filter = k;
                }),
                child: const Text(
                  'See all',
                  style: TextStyle(fontSize: 12.5, color: Brand.muted, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
      if (k == SavedKind.ebook) {
        out.add(
          SizedBox(
            height: 170,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => GestureDetector(
                onTap: () => _open(items[i], all),
                onLongPress: () => _remove(items[i]),
                child: SizedBox(
                  width: 86,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(width: 86, height: 124, child: Img('${items[i].data['coverUrl'] ?? ''}')),
                      ),
                      const SizedBox(height: 6),
                      SmartText(
                        items[i].title,
                        maxLines: 2,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      } else {
        out.add(
          _Card(
            children: [for (final s in items.take(3)) _SavedRow(item: s, onTap: () => _open(s, all), onRemove: () => _remove(s))],
          ),
        );
      }
    }
    return out;
  }

  List<Widget> _flat(List<SavedItem> all) {
    final items = all.where((s) => _filter == null || s.kind == _filter).toList();
    switch (_sort) {
      case _Sort.newest:
        items.sort((a, b) => b.savedAt.compareTo(a.savedAt));
      case _Sort.oldest:
        items.sort((a, b) => a.savedAt.compareTo(b.savedAt));
      case _Sort.name:
        items.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case _Sort.size:
        items.sort((a, b) => b.bytes.compareTo(a.bytes));
    }
    int n(SavedKind? k) => k == null ? all.length : all.where((s) => s.kind == k).length;
    const sortLabel = {_Sort.newest: 'Newest first', _Sort.oldest: 'Oldest first', _Sort.name: 'A to Z', _Sort.size: 'Largest first'};
    return [
      const SizedBox(height: 14),
      SizedBox(
        height: 38,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            for (final k in <SavedKind?>[null, ...SavedKind.values])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('${k == null ? 'All' : _kindLabel[k]} ${n(k)}'),
                  selected: _filter == k,
                  onSelected: (_) => setState(() => _filter = k),
                  showCheckmark: false,
                  selectedColor: Brand.brownDark,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: _filter == k ? Brand.brownDark : const Color(0xFFEFE8DE)),
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(fontSize: 13, fontFamily: 'Lato', color: _filter == k ? Colors.white : Brand.gray, fontWeight: _filter == k ? FontWeight.w700 : FontWeight.w400),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 20, 0),
        child: PopupMenuButton<_Sort>(
          initialValue: _sort,
          onSelected: (v) => setState(() => _sort = v),
          itemBuilder: (_) => [for (final s in _Sort.values) PopupMenuItem(value: s, child: Text(sortLabel[s]!))],
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.swap_vert_rounded, size: 17, color: Brand.muted),
                const SizedBox(width: 6),
                Text(
                  sortLabel[_sort]!,
                  style: const TextStyle(fontSize: 12.5, color: Brand.muted, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
      if (items.isEmpty)
        const EmptyNote('Nothing in this group')
      else
        _Card(
          children: [for (final s in items) _SavedRow(item: s, onTap: () => _open(s, all), onRemove: () => _remove(s), showKind: true)],
        ),
    ];
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
      child: Column(children: children),
    ),
  );
}

class _SavedRow extends StatelessWidget {
  const _SavedRow({required this.item, required this.onTap, required this.onRemove, this.showKind = false});
  final SavedItem item;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final bool showKind;

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).player;
    final isBook = item.kind == SavedKind.ebook;
    final isVideo = item.kind == SavedKind.video;
    final AudioItem? audio = item.isAudio ? item.audio : null;
    final kind = switch (item.kind) {
      SavedKind.audio => 'AUDIO',
      SavedKind.podcast => 'PODCAST',
      SavedKind.ebook => 'EBOOK · PDF',
      SavedKind.video => 'VIDEO',
    };
    final sub = [
      if (!showKind && audio != null && audio.series.isNotEmpty) audio.series,
      if (isBook && '${item.data['author'] ?? ''}'.isNotEmpty) '${item.data['author']}',
      if (isVideo && !showKind && '${item.data['series'] ?? ''}'.isNotEmpty) '${item.data['series']}',
      formatBytes(item.bytes),
      if (showKind) shortDate(item.savedAt),
    ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  SizedBox(width: isBook ? 36 : (isVideo ? 72 : 48), height: 48, child: Img(isBook ? '${item.data['coverUrl'] ?? ''}' : isVideo ? '${item.data['thumbnail'] ?? ''}' : audio!.coverUrl)),
                  if (isVideo) const Positioned.fill(child: Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 22))),
                ],
              ),
            ),
            SizedBox(width: isBook ? 24 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (audio != null && p.current?.id == audio.id)
                    const Padding(padding: EdgeInsets.only(bottom: 3), child: NowPlayingTag())
                  else if (showKind)
                    Text(
                      kind,
                      style: const TextStyle(fontSize: 10, color: Brand.gold, fontWeight: FontWeight.w700, letterSpacing: 1.2),
                    ),
                  SmartText(
                    item.title,
                    maxLines: 1,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: Brand.muted),
                  ),
                ],
              ),
            ),
            if (audio != null)
              ListenableBuilder(
                listenable: p,
                builder: (context, _) {
                  final cur = p.current?.id == audio.id;
                  return Material(
                    color: cur ? Brand.gold : Brand.sand,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => cur ? p.toggle() : p.playQueue([audio], 0),
                      child: SizedBox(
                        width: 38,
                        height: 38,
                        child: Icon(cur && p.player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 20, color: cur ? Colors.white : Brand.brownDark),
                      ),
                    ),
                  );
                },
              ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, size: 19, color: Color(0xFFC3B8A8)),
              onSelected: (_) => onRemove(),
              itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove download'))],
            ),
          ],
        ),
      ),
    );
  }
}
