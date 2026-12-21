import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../../data/models.dart';
import '../app_scope.dart';
import '../format.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/smart_text.dart';

const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

/// Upcoming and past events from the admin's events calendar.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});
  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  bool _past = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.load('events');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final today = DateTime.now();
        final start = DateTime(today.year, today.month, today.day);
        final all = c.list('events');
        bool isPast(Doc e) => e.s('status') == 'Concluded' || (e.d('date')?.isBefore(start) ?? false);
        final upcoming = all.where((e) => !isPast(e)).toList()..sort((a, b) => (a.d('date') ?? DateTime(9999)).compareTo(b.d('date') ?? DateTime(9999)));
        final past = all.where(isPast).toList()..sort((a, b) => (b.d('date') ?? DateTime(0)).compareTo(a.d('date') ?? DateTime(0)));
        final shown = _past ? past : upcoming;
        return SitePage(
          title: 'Events',
          onRefresh: () => c.load('events', force: true),
          children: [
            const OfflineNote(),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CALENDAR',
                    style: TextStyle(color: Brand.gold, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2.2),
                  ),
                  const SizedBox(height: 4),
                  Text('Events & Gatherings', style: agencyStyle(36)),
                  const SizedBox(height: 6),
                  const Text('Lectures, competitions and community programmes. Join us.', style: TextStyle(color: Brand.gray, fontSize: 13.5, height: 1.5)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  backgroundColor: Colors.white,
                  selectedBackgroundColor: Brand.brownDark,
                  selectedForegroundColor: Colors.white,
                  foregroundColor: Brand.brown,
                  side: const BorderSide(color: Color(0xFFEDE7DD)),
                ),
                segments: [
                  ButtonSegment(value: false, label: Text('Upcoming (${upcoming.length})')),
                  ButtonSegment(value: true, label: Text('Past (${past.length})')),
                ],
                selected: {_past},
                onSelectionChanged: (s) => setState(() => _past = s.first),
              ),
            ),
            const SizedBox(height: 20),
            if (!c.has('events'))
              const SkeletonList(count: 4)
            else if (shown.isEmpty)
              EmptyNote(_past ? 'No past events yet.' : 'No upcoming events right now. Check back soon.', icon: Icons.event_outlined)
            else
              for (final e in shown) EventCard(event: e, past: _past),
          ],
        );
      },
    );
  }
}

class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.event, this.past = false});
  final Doc event;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final d = e.d('date');
    final status = e.s('status');
    final title = e.s('title');
    final ar = isArabic(title);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => _showDetails(context, e),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 60,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(color: past ? const Color(0xFFF3F4F6) : Brand.brownDark, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    children: [
                      Text(d == null ? '--' : '${d.day}', style: agencyStyle(26, color: past ? Brand.gray : Colors.white, height: 1)),
                      const SizedBox(height: 2),
                      Text(
                        d == null ? '' : _months[d.month - 1],
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: past ? Brand.gray : Brand.gold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Tag(e.opt('category') ?? 'Event', color: Brand.gold),
                          if (status == 'Postponed') ...[const SizedBox(width: 6), const Tag('Postponed', color: Color(0xFFDC2626))],
                        ],
                      ),
                      const SizedBox(height: 6),
                      SmartText(
                        title,
                        maxLines: 2,
                        style: ar ? const TextStyle(fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w700, color: Brand.brownDark) : agencyStyle(21, height: 1.1),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [if (e.s('time').isNotEmpty) _Info(Icons.schedule_rounded, e.s('time')), _Info(Icons.place_outlined, e.opt('location') ?? 'Venue to be announced')],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void _showDetails(BuildContext context, Doc e) {
    final d = e.d('date');
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Brand.sand,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Brand.lightGray, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 20),
            Tag(e.opt('category') ?? 'Event', color: Brand.gold),
            const SizedBox(height: 8),
            SmartText(e.s('title'), style: agencyStyle(30, height: 1.05)),
            const SizedBox(height: 16),
            _Info(Icons.calendar_today_outlined, d == null ? 'Date to be announced' : longDate(d), big: true),
            if (e.s('time').isNotEmpty) ...[const SizedBox(height: 8), _Info(Icons.schedule_rounded, e.s('time'), big: true)],
            const SizedBox(height: 8),
            _Info(Icons.place_outlined, e.opt('location') ?? 'Venue details to be announced', big: true),
            if (e.s('status').isNotEmpty) ...[const SizedBox(height: 8), _Info(Icons.info_outline_rounded, e.s('status'), big: true)],
            if (e.s('description').isNotEmpty) ...[const SizedBox(height: 20), SmartText(e.s('description'), style: const TextStyle(fontSize: 14.5, height: 1.65, color: Color(0xFF4B5563)))],
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text, {this.big = false});
  final IconData icon;
  final String text;
  final bool big;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: big ? 18 : 13, color: Brand.gold),
      SizedBox(width: big ? 10 : 4),
      Flexible(
        child: Text(
          text,
          style: TextStyle(fontSize: big ? 14 : 12, color: big ? Brand.brownDark : Brand.gray),
        ),
      ),
    ],
  );
}
