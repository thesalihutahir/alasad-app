import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../theme.dart';
import '../widgets/cover.dart';
import '../widgets/smart_text.dart';
import '../widgets/status_banner.dart';
import 'series_detail_screen.dart';

class SeriesScreen extends StatelessWidget {
  const SeriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final catalog = AppScope.of(context).catalog;
    return ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        final list = catalog.series.where((s) => catalog.audiosInSeries(s.title).isNotEmpty).toList();
        return RefreshIndicator(
          color: Brand.gold,
          onRefresh: catalog.refresh,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: StatusBanner(catalog: catalog)),
              if (list.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: catalog.loading
                        ? const CircularProgressIndicator(color: Brand.gold)
                        : Text('No series yet.', style: Theme.of(context).textTheme.bodyMedium),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisSpacing: 20,
                      crossAxisSpacing: 14,
                      childAspectRatio: 0.72,
                    ),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final s = list[i];
                      final count = catalog.audiosInSeries(s.title).length;
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SeriesDetailScreen(series: s))),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LayoutBuilder(builder: (context, box) => Cover(url: s.cover, size: box.maxWidth, radius: 16)),
                            const SizedBox(height: 10),
                            SmartText(s.title, maxLines: 2, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14)),
                            const SizedBox(height: 2),
                            Text('$count ${count == 1 ? 'audio' : 'audios'}', style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
