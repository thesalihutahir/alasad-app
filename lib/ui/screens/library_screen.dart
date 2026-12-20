import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/audio_tile.dart';
import '../widgets/status_banner.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _query = '';
  String? _category;

  List<AudioItem> _filter(List<AudioItem> all) {
    final q = _query.trim().toLowerCase();
    return all.where((a) {
      if (_category != null && a.category != _category) return false;
      if (q.isEmpty) return true;
      return a.title.toLowerCase().contains(q) || a.series.toLowerCase().contains(q) || a.speaker.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = AppScope.of(context).catalog;
    return ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        final items = _filter(catalog.audios);
        final cats = catalog.categories;
        return RefreshIndicator(
          color: Brand.gold,
          onRefresh: catalog.refresh,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search audios, series or speakers',
                      prefixIcon: const Icon(Icons.search_rounded, color: Brand.muted),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Brand.line)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Brand.line)),
                    ),
                  ),
                ),
              ),
              if (cats.length > 1)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      children: [
                        for (final c in [null, ...cats])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(c ?? 'All'),
                              selected: _category == c,
                              onSelected: (_) => setState(() => _category = c),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              SliverToBoxAdapter(child: StatusBanner(catalog: catalog)),
              if (catalog.audios.isEmpty && catalog.loading)
                const SliverFillRemaining(child: Center(child: CircularProgressIndicator(color: Brand.gold)))
              else if (items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        catalog.audios.isEmpty ? 'No audios yet.' : 'No audios match your search.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ),
                )
              else
                SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(indent: 82),
                  itemBuilder: (context, i) => AudioTile(audio: items[i], queue: items, index: i),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
        );
      },
    );
  }
}
