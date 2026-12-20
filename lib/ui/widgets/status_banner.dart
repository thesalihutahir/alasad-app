import 'package:material_ui/material_ui.dart';

import '../../services/catalog.dart';
import '../theme.dart';

/// A quiet line under the search bar when the app is offline or failed to refresh.
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key, required this.catalog});

  final Catalog catalog;

  @override
  Widget build(BuildContext context) {
    final msg = catalog.error;
    if (msg == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Brand.gold.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 18, color: Brand.gold),
          const SizedBox(width: 10),
          Expanded(child: Text(msg, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Brand.brown))),
          TextButton(onPressed: catalog.loading ? null : catalog.refresh, child: const Text('Retry')),
        ],
      ),
    );
  }
}
