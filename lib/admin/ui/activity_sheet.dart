import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../data.dart';
import 'info_sheet.dart';

/// Details of one Activity Log entry, with the same fields and order as the
/// website admin's activity modal.
Future<void> showActivitySheet(BuildContext context, Map<String, dynamic> e) => showInfoSheet<void>(context, (_) => ActivitySheet(entry: e));

const activityCategoryLabels = {
  'auth': 'Sign-in',
  'content': 'Content',
  'media': 'Media',
  'admin': 'Administrators',
  'admins': 'Administrators',
  'settings': 'Settings',
  'finance': 'Finance',
  'security': 'Security',
  'system': 'System',
};

String activityOutcomeLabel(String o) => switch (o) {
  'denied' => 'Denied',
  'failed' => 'Failed',
  '' => '',
  _ => 'Success',
};

String _roleLabel(String r) => switch (r) {
  'primary' => 'Primary Super Admin',
  'super_admin' => 'Super Admin',
  'admin' => 'Admin',
  'system' => 'System',
  _ => r,
};

class ActivitySheet extends StatelessWidget {
  const ActivitySheet({super.key, required this.entry});
  final Map<String, dynamic> entry;

  String _s(String k) => '${entry[k] ?? ''}'.trim();

  @override
  Widget build(BuildContext context) {
    final cat = _s('category');
    final when = asDate(entry['createdAt']);
    final outcome = activityOutcomeLabel(_s('outcome').isEmpty ? 'success' : _s('outcome'));
    final changes = entry['changes'] is Map ? (entry['changes'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    return InfoSheet(
      kicker: 'Activity · ${activityCategoryLabels[cat] ?? (cat.isEmpty ? 'System' : cat)}',
      title: _s('summary').isEmpty ? _s('action') : _s('summary'),
      chips: [outcome],
      facts: [
        if (when != null) InfoFact('When', watDateTime(when), wide: true),
        InfoFact('Person', _s('actorName')),
        InfoFact('Role', _roleLabel(_s('actorRole'))),
        InfoFact('Email', _s('actorEmail'), wide: true),
        InfoFact('Action', _s('action')),
        InfoFact('Outcome', outcome),
        InfoFact('Item', _s('entityTitle'), wide: true),
        InfoFact('Reason', _s('reason'), wide: true),
        InfoFact('IP address', _s('ip'), wide: true),
        InfoFact('Device', _s('userAgent'), wide: true),
      ],
      children: [
        if (changes.isNotEmpty)
          InfoBlock(
            label: 'What changed',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in changes.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      c.key,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Brand.brownDark),
                    ),
                  ),
                  ..._diff(c.value),
                ],
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _diff(dynamic v) {
    String show(dynamic x) => x == null || '$x'.isEmpty ? '(empty)' : (x is List ? x.join(', ') : '$x');
    if (v is Map && (v.containsKey('from') || v.containsKey('to'))) {
      return [
        Text(
          show(v['from']),
          style: const TextStyle(fontSize: 12.5, height: 1.45, color: Color(0xFFB54A2A), decoration: TextDecoration.lineThrough, decorationColor: Color(0xFFB54A2A)),
        ),
        Text(
          show(v['to']),
          style: const TextStyle(fontSize: 12.5, height: 1.45, color: Color(0xFF2E7D4F), fontWeight: FontWeight.w600),
        ),
      ];
    }
    return [Text(show(v), style: const TextStyle(fontSize: 12.5, height: 1.45, color: Color(0xFF2E7D4F)))];
  }
}
