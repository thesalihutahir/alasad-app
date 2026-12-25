import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../router.dart';
import '../site.dart';
import '../theme.dart';

/// Pages that are planned for the next stages of the app. Until then they open
/// on the website.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.path});

  final String path;

  String get _title {
    final last = path.split('/').where((p) => p.isNotEmpty).lastOrNull ?? 'Page';
    return last.split('-').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return SitePage(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 64, 28, 64),
          child: Column(
            children: [
              const Icon(Icons.construction_rounded, size: 44, color: Brand.gold),
              const SizedBox(height: 16),
              Text(_title, textAlign: TextAlign.center, style: agencyStyle(32)),
              const SizedBox(height: 10),
              const Text(
                'This page is coming to the app soon. You can open it on the website for now.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Brand.gray, fontSize: 14, height: 1.5),
              ),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Brand.gold, padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14)),
                onPressed: () => openOnWebsite(path),
                child: Text('Open on website', style: agencyStyle(18, color: Colors.white)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
