import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';
import 'web_frame.dart';

import '../../config.dart';
import '../site.dart';
import '../theme.dart';

/// The website's spam check (Cloudflare Turnstile) shown in a small sheet.
/// It loads the website's /app-check page, which runs the check and hands the
/// token back through the "AefCheck" channel. Returns null if it is closed or fails.
class HumanCheck {
  static Future<String?> token(BuildContext context) => showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => const _CheckSheet(),
      );
}

class _CheckSheet extends StatefulWidget {
  const _CheckSheet();
  @override
  State<_CheckSheet> createState() => _CheckSheetState();
}

class _CheckSheetState extends State<_CheckSheet> {
  bool _failed = false;
  void _got(String m) {
    final t = m.trim();
    if (!mounted) return;
    if (t.isEmpty || t == 'error') {
      setState(() => _failed = true);
    } else {
      Navigator.of(context).pop(t);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Quick check', style: agencyStyle(22)),
              const SizedBox(height: 6),
              const Text('Please confirm you are a person, then your form will be sent.', textAlign: TextAlign.center, style: TextStyle(color: Brand.brown, fontSize: 13)),
              const SizedBox(height: 12),
              SizedBox(
                height: 120,
                child: _failed
                    ? const Center(child: Text('The check could not load. Please try again later.', style: TextStyle(color: Brand.brown)))
                    : WebFrame(url: '${AppConfig.siteUrl}/app-check', background: Colors.white, onMessage: _got, onError: () => setState(() => _failed = true)),
              ),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel', style: TextStyle(color: Brand.brown))),
            ],
          ),
        ),
      );
}
