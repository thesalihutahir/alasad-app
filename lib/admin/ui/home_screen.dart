import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../../ui/widgets/skeleton.dart';
import '../data.dart';
import 'activity_sheet.dart';
import 'alerts_screen.dart';
import 'kit.dart';
import 'more_screen.dart';
import 'notify_screen.dart';
import 'scope.dart';
import 'shell.dart';
import '../errors.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _Summary {
  int uploads = 0;
  int plays = 0;
  double donations = 0;
  List<Map<String, dynamic>> activity = const [];
}

class _HomeScreenState extends State<HomeScreen> {
  _Summary? _s;
  String? _error;

  static const _media = ['audios', 'videos', 'podcasts', 'ebooks', 'articles', 'news', 'research', 'gallery_photos'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool force = false}) async {
    final data = AdminScope.read(context);
    data.alerts.load();
    try {
      final s = _Summary();
      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month);
      bool thisMonth(Map<String, dynamic> d) => (asDate(d['createdAt'])?.isAfter(monthStart) ?? false);
      await Future.wait([
        for (final c in _media)
          data
              .list(c, force: force)
              .then((rows) {
                s.uploads += rows.where(thisMonth).length;
                if (c == 'audios' || c == 'podcasts') {
                  for (final r in rows) {
                    s.plays += (r['plays'] is num) ? (r['plays'] as num).toInt() : 0;
                  }
                }
                return rows;
              })
              .catchError((_) => <Map<String, dynamic>>[]),
        if (data.can('finance.read'))
          data
              .list('donations', force: force)
              .then((rows) {
                for (final r in rows.where((d) => d['status'] == 'Success' && thisMonth(d))) {
                  s.donations += double.tryParse('${r['amount'] ?? 0}') ?? 0;
                }
                return rows;
              })
              .catchError((_) => <Map<String, dynamic>>[]),
        data.api
            .audit()
            .then((r) => s.activity = [for (final e in (r['entries'] as List? ?? const [])) (e as Map).cast<String, dynamic>()].take(4).toList())
            .catchError((_) => <Map<String, dynamic>>[]),
        data.attention().catchError((_) => <String, int>{}),
      ]);
      if (mounted) {
        setState(() {
          _s = s;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    }
  }

  String _money(double v) {
    if (v >= 1e6) return '₦${(v / 1e6).toStringAsFixed(1)}m';
    if (v >= 1e3) return '₦${(v / 1e3).toStringAsFixed(0)}k';
    return '₦${v.toStringAsFixed(0)}';
  }

  String _short(int v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : '$v';

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final p = data.profile;
    final s = _s;
    final counts = data.counts;
    final shell = AdminShell.maybeOf(context);
    return AdminPage(
      onRefresh: () => _load(force: true),
      leading: Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Same greeting as the public app.
            const Text(
              'أهلاً وسهلاً',
              textDirection: TextDirection.rtl,
              style: TextStyle(fontFamily: 'Tajawal', fontSize: 21, height: 1.3, fontWeight: FontWeight.w700, color: Brand.brownDark),
            ),
            Row(
              children: [
                Flexible(
                  child: Text(
                    p?.firstName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF9A8D7C)),
                  ),
                ),
                if ((p?.roleLabel ?? '').isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      p!.roleLabel.toUpperCase(),
                      style: const TextStyle(color: Brand.beige, fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.3),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      actions: [
        // The admin's own notifications (messages, applications, other admins' changes).
        ListenableBuilder(
          listenable: data.alerts,
          builder: (context, _) => RoundButton(icon: Icons.notifications_none_rounded, tooltip: 'Notifications', badge: data.alerts.unseen, onTap: () => showAlerts(context)),
        ),
        // The logo is Arabic, so it always sits on the right (same round mark as the public app).
        Container(
          width: 46,
          height: 46,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Brand.brownDark.withValues(alpha: 0.08), blurRadius: 10)],
          ),
          child: Image.asset('assets/images/mark.png', semanticLabel: 'Al-Asad Education Foundation'),
        ),
      ],
      children: [
        // ---- this month ----
        Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(26)),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: -70,
                top: -80,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: const BoxDecoration(color: Color(0xFF5A3F20), shape: BoxShape.circle),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'THIS MONTH',
                    style: TextStyle(fontSize: 10.5, letterSpacing: 2, fontWeight: FontWeight.w700, color: Brand.gold),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _Stat(value: s == null ? null : '${s.uploads}', label: 'New uploads'),
                      _Stat(value: s == null ? null : _short(s.plays), label: 'Total plays'),
                      if (data.can('finance.read'))
                        _Stat(value: s == null ? null : _money(s.donations), label: 'Donations', gold: true)
                      else
                        _Stat(value: s == null ? null : '${counts['messages'] ?? 0}', label: 'New messages', gold: true),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),

        // ---- quick actions ----
        const Eyebrow('Quick actions'),
        Row(
          children: [
            for (final q in [
              (Icons.mic_none_rounded, 'Audio', () => shell?.openContent('audios', create: true)),
              (Icons.smart_display_outlined, 'Video', () => shell?.openContent('videos', create: true)),
              (Icons.article_outlined, 'Article', () => shell?.openContent('articles', create: true)),
              (Icons.send_outlined, 'Notify', () => pushFull(context, AdminScope(data: data, child: const NotifyScreen()))),
            ]) ...[
              Expanded(
                child: FadeSlideIn(
                  index: ['Audio', 'Video', 'Article', 'Notify'].indexOf(q.$2),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: q.$3,
                    child: Column(
                      children: [
                        Container(
                          height: 62,
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                          child: Center(child: Icon(q.$1, color: Brand.gold, size: 25)),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          q.$2,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.brownDark),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (q.$2 != 'Notify') const SizedBox(width: 10),
            ],
          ],
        ),

        // ---- needs attention ----
        Eyebrow('Needs attention', trailing: LinkText('See inbox', onTap: () => shell?.openInbox(0))),
        if (s == null && _error == null)
          const SkeletonCard(rows: 3)
        else
          Builder(
            builder: (_) {
              final rows = <Widget>[
                if ((counts['messages'] ?? 0) > 0)
                  Row2(leading: const IconBubble(Icons.mail_outline_rounded), title: _plural(counts['messages']!, 'unread message'), subtitle: 'Contact form', onTap: () => shell?.openInbox(0)),
                if ((counts['volunteers'] ?? 0) > 0)
                  Row2(
                    leading: const IconBubble(Icons.people_outline_rounded),
                    title: _plural(counts['volunteers']!, 'volunteer application'),
                    subtitle: 'Waiting for review',
                    onTap: () => shell?.openInbox(2),
                  ),
                if ((counts['partners'] ?? 0) > 0)
                  Row2(
                    leading: const IconBubble(Icons.handshake_outlined),
                    title: _plural(counts['partners']!, 'partnership inquiry', 'partnership inquiries'),
                    subtitle: 'Waiting for review',
                    onTap: () => shell?.openInbox(3),
                  ),
                if ((counts['donations'] ?? 0) > 0)
                  Row2(
                    leading: const IconBubble(Icons.volunteer_activism_outlined),
                    title: _plural(counts['donations']!, 'donation to confirm'),
                    subtitle: 'Bank transfers',
                    onTap: () => push(context, const DonationsScreen()),
                  ),
              ];
              if (rows.isEmpty) return const EmptyPanel('All caught up. Nothing is waiting for you.', icon: Icons.check_circle_outline_rounded);
              return CardList(spaced: true, children: rows);
            },
          ),

        // ---- recent activity ----
        Eyebrow('Recent activity', trailing: LinkText('Activity log', onTap: () => push(context, const ActivityScreen()))),
        if (_error != null)
          ErrorPanel(_error!, onRetry: () => _load(force: true))
        else if (s == null)
          const SkeletonCard(rows: 2)
        else if (s.activity.isEmpty)
          const EmptyPanel('No activity yet.', icon: Icons.history_rounded)
        else
          CardList(
            children: [
              for (final e in s.activity)
                Row2(
                  leading: Avatar('${e['actorName'] ?? '?'}', size: 38, photoUrl: e['actorUid'] == p?.uid ? p?.photoURL : null),
                  title: '${e['summary'] ?? e['action'] ?? ''}',
                  subtitle: [e['actorName'], ago(asDate(e['createdAt']))].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
                  bold: false,
                  onTap: () => showActivitySheet(context, e),
                ),
            ],
          ),
      ],
    );
  }

  String _plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.gold = false});
  final String? value;
  final String label;
  final bool gold;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        value == null
            ? Shimmer(child: Bone(width: 56, height: 26, radius: 8, margin: const EdgeInsets.only(bottom: 4, top: 4)))
            : Text(
                value!,
                style: TextStyle(fontFamily: 'Agency', fontSize: 30, color: gold ? Brand.gold : Brand.sand, fontFamilyFallback: const ['Lato']),
              ),
        Text(label, style: TextStyle(fontSize: 11.5, color: Brand.sand.withValues(alpha: 0.65))),
      ],
    ),
  );
}
