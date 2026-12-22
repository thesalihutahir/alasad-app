import 'package:material_ui/material_ui.dart';

import '../alerts.dart';
import 'activity_sheet.dart';
import 'inbox_screen.dart';
import 'info_sheet.dart';
import 'kit.dart';
import 'more_screen.dart' show DonationsScreen;
import 'scope.dart';

/// Opens the admin notifications as a modal, like the website admin's bell.
Future<void> showAlerts(BuildContext context) {
  final data = AdminScope.read(context);
  return showInfoSheet<void>(context, (_) => AdminScope(data: data, child: const AlertsScreen()));
}

/// Admin notifications (the bell on Home): new messages and applications,
/// donations waiting for confirmation, and what other admins did recently.
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  AdminAlerts? _alerts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final a = AdminScope.read(context).alerts;
      _alerts = a;
      await a.load();
    });
  }

  @override
  void dispose() {
    // Everything listed has now been seen.
    _alerts?.markSeen();
    super.dispose();
  }

  (IconData, String) _look(String kind) => switch (kind) {
    'message' => (Icons.mail_outline_rounded, 'Message'),
    'volunteer' => (Icons.volunteer_activism_outlined, 'Volunteer'),
    'partner' => (Icons.handshake_outlined, 'Partnership'),
    'donation' => (Icons.payments_outlined, 'Donation'),
    _ => (Icons.history_rounded, 'Activity'),
  };

  Future<void> _open(AdminAlert a) async {
    final data = AdminScope.read(context);
    switch (a.kind) {
      case 'activity':
        await showActivitySheet(context, a.item);
      case 'donation':
        await pushFull(context, AdminScope(data: data, child: const DonationsScreen()));
      default:
        final kind = inboxKinds.firstWhere((k) => k.collection == a.collection, orElse: () => inboxKinds.first);
        await showInboxItem(context, kind, a.item);
        if (mounted) data.alerts.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = AdminScope.of(context).alerts;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final items = a.items;
        final fresh = items?.where(a.isNew).toList() ?? const [];
        final older = items?.where((x) => !a.isNew(x)).toList() ?? const [];
        Widget row(AdminAlert x, {required bool isNew}) {
          final (icon, tag) = _look(x.kind);
          return Row2(
            leading: IconBubble(icon, dark: isNew),
            tag: tag,
            meta: ago(x.at),
            title: x.title,
            subtitle: x.subtitle,
            bold: isNew,
            onTap: () => _open(x),
          );
        }

        final n = fresh.length;
        return InfoSheet(
          kicker: 'Admin',
          title: 'Notifications',
          chips: [if (items != null) (n == 0 ? 'Nothing new' : '$n new since you last looked')],
          children: [
            if (items == null)
              const SkeletonCard(rows: 4)
            else if (items.isEmpty)
              const EmptyPanel('No notifications. New messages, applications and other admins\' changes show here.', icon: Icons.notifications_none_rounded)
            else ...[
              if (fresh.isNotEmpty) CardList(spaced: true, children: [for (final x in fresh) row(x, isNew: true)]),
              if (older.isNotEmpty) ...[
                const Eyebrow('Earlier'),
                CardList(spaced: true, children: [for (final x in older) row(x, isNew: false)]),
              ],
            ],
          ],
        );
      },
    );
  }
}
