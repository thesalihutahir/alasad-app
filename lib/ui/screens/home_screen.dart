import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../../data/models.dart';
import '../../services/forms.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/smart_text.dart';
import 'audio_play_screen.dart';
import 'podcast_play_screen.dart';
import 'video_screen.dart';
import 'audios_screen.dart' show AudioRow;
import 'ebooks_screen.dart' show EbookScreen;
import 'podcasts_screen.dart' show youtubeThumb;
import '../../services/player.dart';
import '../../services/push.dart';
import '../widgets/skeleton.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _cols = ['articles', 'news', 'videos', 'podcasts', 'audios', 'audio_series', 'programs', 'events'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    final c = AppScope.of(context).content;
    await Future.wait([c.loadAll(_cols, force: force), c.loadDoc('general_settings/homepage')]);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final home = c.doc('general_settings/homepage');
        bool show(String key) => !(home?['sections'] is Map && (home!['sections'] as Map)[key] == false);
        final loading = !c.has('audios');
        final hero = home?['hero'] is Map ? Map<String, dynamic>.from(home!['hero'] as Map) : const <String, dynamic>{};
        return SitePage(
          header: false,
          onRefresh: () => _load(force: true),
          children: loading
              ? const [HomeSkeleton()]
              : [
                  const _Greeting(),
                  const OfflineNote(),
                  if (home?['ticker'] is Map && (home!['ticker'] as Map)['enabled'] == true && '${(home['ticker'] as Map)['text'] ?? ''}'.isNotEmpty)
                    _Ticker(ticker: Map<String, dynamic>.from(home['ticker'] as Map)),
                  _HeroCard(hero: hero),
                  const _ContinueListening(),
                  const _QuickAccess(),
                  if (show('showLectures') || show('showAudios')) _Featured(c: c, audios: _audios(c, home)),
                  if (show('showAudios')) _LatestAudios(audios: _audios(c, home)),
                  if (show('showUpdates')) _Updates(items: _updates(c, home), loading: loading),
                  _ActiveProgram(program: _program(c), loading: loading),
                  if (show('showEvents')) _Events(events: _events(c), loading: loading),
                  const _VisionMission(),
                  const _Quote(),
                  const _Newsletter(),
                ],
        );
      },
    );
  }

  List<Doc> _updates(ContentStore c, Doc? home) {
    final articles = [
      for (final a in c.list('articles'))
        if (a['status'] == 'Published') {...a, '_type': 'article', '_cat': 'Article', '_img': a['featuredImage'], '_date': a['createdAt']},
    ];
    final news = [
      for (final n in c.list('news'))
        if (n['status'] == 'Published')
          {...n, '_type': 'news', '_cat': 'News', 'title': n['headline'] ?? n['title'], 'excerpt': n['shortDescription'] ?? n['excerpt'], '_img': n['featuredImage'], '_date': n['createdAt']},
    ];
    final all = [...articles, ...news]..sort((a, b) => (b.d('_date') ?? DateTime(0)).compareTo(a.d('_date') ?? DateTime(0)));
    var top = all.take(3).toList();
    final featuredId = home?['featured'] is Map ? '${(home!['featured'] as Map)['articleId'] ?? ''}' : '';
    if (featuredId.isNotEmpty) {
      final f = all.where((u) => u.id == featuredId).firstOrNull;
      if (f != null) top = [f, ...all.where((u) => u.id != featuredId)].take(3).toList();
    }
    return top;
  }

  Doc? _program(ContentStore c) => c.list('programs').where((p) => p['status'] == 'Active').firstOrNull;

  List<AudioItem> _audios(ContentStore c, Doc? home) {
    final covers = {for (final s in c.list('audio_series')) s.s('title'): s.opt('cover')};
    final list = [...c.list('audios')]..sort((a, b) => (b.d('createdAt') ?? DateTime(0)).compareTo(a.d('createdAt') ?? DateTime(0)));
    var items = [for (final a in list) AudioItem.fromMap(a).withCover(a.opt('thumbnail') ?? covers[a.s('series')])];
    final featuredId = home?['featured'] is Map ? '${(home!['featured'] as Map)['audioId'] ?? ''}' : '';
    if (featuredId.isNotEmpty) {
      final f = items.where((a) => a.id == featuredId).firstOrNull;
      if (f != null) items = [f, ...items.where((a) => a.id != featuredId)];
    }
    return items.take(5).toList();
  }

  List<Doc> _events(ContentStore c) {
    final list = c.list('events').where((e) => e['status'] == 'Upcoming').toList()..sort((a, b) => (a.d('date') ?? DateTime(9999)).compareTo(b.d('date') ?? DateTime(9999)));
    return list.take(3).toList();
  }
}

class _Ticker extends StatelessWidget {
  const _Ticker({required this.ticker});
  final Map<String, dynamic> ticker;
  @override
  Widget build(BuildContext context) {
    final link = '${ticker['link'] ?? ''}';
    return InkWell(
      onTap: link.isEmpty ? null : () => link.startsWith('http') ? openExternal(link) : go(context, link),
      child: Container(
        width: double.infinity,
        color: Brand.brownDark,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          '${ticker['text']}${link.isEmpty ? '' : '  →'}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _Updates extends StatelessWidget {
  const _Updates({required this.items, required this.loading});
  final List<Doc> items;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Brand.sand.withValues(alpha: 0.3),
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          const SectionTitle('Latest Updates'),
          const SizedBox(height: 28),
          if (loading)
            for (var i = 0; i < 2; i++) const _Skeleton(height: 320)
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text('No updates available at the moment.', style: agencyStyle(19, color: Brand.lightGray)),
            )
          else
            for (final u in items) _UpdateCard(item: u),
          const SizedBox(height: 8),
          DashedButton('View All Updates', onTap: () => go(context, '/blogs')),
        ],
      ),
    );
  }
}

class _UpdateCard extends StatelessWidget {
  const _UpdateCard({required this.item});
  final Doc item;

  @override
  Widget build(BuildContext context) {
    final dm = dayMonth(item.d('_date'));
    final title = item.s('title');
    final excerpt = item.s('excerpt');
    final ar = isArabic(title);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFF3F4F6)),
        ),
        child: InkWell(
          onTap: () => go(context, '/blogs/read/${item.id}?type=${item.s('_type')}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 208,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    item.opt('_img') == null
                        ? Container(
                            color: const Color(0xFFF3F4F6),
                            child: Center(
                              child: Text('No Image', style: agencyStyle(17, color: Brand.lightGray)),
                            ),
                          )
                        : Img(item.opt('_img')),
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: Brand.brownDark.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          (item.opt('category') ?? item.s('_cat')).toUpperCase(),
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 12, color: Brand.lightGray),
                        const SizedBox(width: 6),
                        Text('${dm.day} ${dm.month}', style: const TextStyle(fontSize: 12, color: Brand.lightGray)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SmartText(
                      title,
                      textAlign: ar ? TextAlign.right : TextAlign.left,
                      style: ar ? const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.25) : agencyStyle(22, height: 1.1),
                    ),
                    const SizedBox(height: 12),
                    SmartText(
                      excerpt.isEmpty ? 'Click to read more details...' : excerpt,
                      maxLines: 3,
                      textAlign: isArabic(excerpt) ? TextAlign.right : TextAlign.left,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF4B5563), height: 1.6),
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFFF9FAFB)),
                    const SizedBox(height: 14),
                    const Row(
                      children: [
                        Text(
                          'READ MORE',
                          style: TextStyle(color: Brand.gold, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2),
                        ),
                        SizedBox(width: 4),
                        Icon(Icons.arrow_forward_rounded, size: 12, color: Brand.gold),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveProgram extends StatelessWidget {
  const _ActiveProgram({required this.program, required this.loading});
  final Doc? program;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final p = program;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFF9FAFB))),
      ),
      child: Column(
        children: [
          const SectionTitle('Active Program'),
          const SizedBox(height: 28),
          if (loading)
            const _Skeleton(height: 260)
          else if (p == null)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.symmetric(vertical: 40),
              width: double.infinity,
              decoration: BoxDecoration(color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(24)),
              child: const Text(
                'No active programs found.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Brand.lightGray),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  children: [
                    Positioned.fill(child: Img(p.opt('coverImage') ?? 'assets/images/heroes/programs-overview-hero.webp')),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xE6000000), Color(0x80000000), Color(0x00000000)])),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 40),
                          if (p.s('category').isNotEmpty) Tag(p.s('category'), color: Brand.gold, filled: true, size: 10),
                          const SizedBox(height: 16),
                          SmartText(p.s('title'), style: agencyStyle(34, color: Colors.white, height: 1.05)),
                          const SizedBox(height: 14),
                          SmartText(p.s('excerpt'), maxLines: 4, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 14, height: 1.55)),
                          const SizedBox(height: 28),
                          Material(
                            color: Colors.white,
                            shape: const StadiumBorder(),
                            child: InkWell(
                              customBorder: const StadiumBorder(),
                              onTap: () => go(context, '/programs/${p.id}'),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 32, vertical: 13),
                                child: Text(
                                  'View Program Details',
                                  style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 32),
          DashedButton('View All Programs', onTap: () => go(context, '/programs')),
        ],
      ),
    );
  }
}

class _Events extends StatelessWidget {
  const _Events({required this.events, required this.loading});
  final List<Doc> events;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Brand.sand.withValues(alpha: 0.3),
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Upcoming Events', size: 38, subtitle: 'Join us in our journey of knowledge and community.'),
          const SizedBox(height: 32),
          if (loading)
            const _Skeleton(height: 300)
          else if (events.isEmpty)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.symmetric(vertical: 48),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.calendar_today_outlined, size: 36, color: Color(0xFFD1D5DB)),
                  const SizedBox(height: 8),
                  Text('No Upcoming Events', style: agencyStyle(20, color: Brand.lightGray)),
                  const SizedBox(height: 4),
                  const Text('Stay tuned for future announcements.', style: TextStyle(color: Brand.lightGray, fontSize: 13)),
                ],
              ),
            )
          else
            SizedBox(
              height: 360,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                itemCount: events.length,
                separatorBuilder: (_, _) => const SizedBox(width: 20),
                itemBuilder: (context, i) => _EventCard(event: events[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event});
  final Doc event;

  @override
  Widget build(BuildContext context) {
    final dm = dayMonth(event.d('date'));
    return Container(
      width: 290,
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFF3F4F6)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Brand.sand.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Brand.gold.withValues(alpha: 0.1)),
                ),
                child: Column(
                  children: [
                    Text(dm.day, style: agencyStyle(30, height: 1)),
                    const SizedBox(height: 4),
                    Text(
                      dm.month,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2, color: Brand.brownDark),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFF3F4F6)),
                ),
                child: Text(
                  (event.opt('category') ?? 'Event').toUpperCase(),
                  style: const TextStyle(fontSize: 10, color: Brand.lightGray, fontWeight: FontWeight.w700, letterSpacing: 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SmartText(event.s('title'), maxLines: 3, style: agencyStyle(25, height: 1.1)),
          const SizedBox(height: 10),
          Expanded(
            child: SmartText(event.s('description'), maxLines: 3, style: const TextStyle(fontSize: 13.5, color: Brand.gray, height: 1.5)),
          ),
          const Divider(color: Color(0xFFF3F4F6)),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(color: Brand.sand, shape: BoxShape.circle),
                child: const Icon(Icons.location_on_outlined, size: 14, color: Brand.gold),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(event.opt('location') ?? 'Venue details to be announced', style: const TextStyle(fontSize: 12, color: Brand.gray, height: 1.5)),
              ),
            ],
          ),
          if (event.s('time').isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const SizedBox(width: 4),
                const Icon(Icons.access_time_rounded, size: 14, color: Brand.lightGray),
                const SizedBox(width: 12),
                Text(event.s('time'), style: const TextStyle(fontSize: 12, color: Brand.lightGray)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _VisionMission extends StatelessWidget {
  const _VisionMission();

  @override
  Widget build(BuildContext context) {
    Widget card(String title, String text) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 28),
      padding: const EdgeInsets.all(36),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(width: 12),
              Text(title, style: agencyStyle(32, color: Colors.white)),
            ],
          ),
          const SizedBox(height: 16),
          Text(text, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 15.5, height: 1.6)),
        ],
      ),
    );
    const icons = [
      ('EDUCATIONAL\nSUPPORT', Icons.school_outlined, '/programs/educational-support'),
      ('COMMUNITY\nDEVELOPMENT', Icons.volunteer_activism_outlined, '/programs/community-development'),
      ('TRAINING &\nINNOVATION', Icons.lightbulb_outline_rounded, '/programs/training-and-innovation'),
    ];
    return Container(
      color: Brand.gold,
      child: Stack(
        children: [
          const Positioned.fill(child: Opacity(opacity: 0.12, child: Img('assets/images/sheikh1.webp'))),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 72, 24, 56),
            child: Column(
              children: [
                card('Vision', "To be a leading force in transforming education through Qur'an values, excellence in learning, and empowerment of communities."),
                card('Mission', "Expanding access to knowledge through Qur'an-centered and community driven education that nurtures both mind and soul."),
                const SizedBox(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final (label, icon, path) in icons)
                      SizedBox(
                        width: 104,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => go(context, path),
                          child: Column(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                                ),
                                child: Icon(icon, color: Colors.white, size: 30),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: agencyStyle(11, color: Colors.white.withValues(alpha: 0.85)).copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.4),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 64, 24, 64),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(36, 44, 36, 40),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Brand.gold.withValues(alpha: 0.2)),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: -14,
                  top: -26,
                  child: Text(
                    '“',
                    style: TextStyle(fontSize: 56, color: Brand.sand.withValues(alpha: 0.9), fontFamily: 'serif'),
                  ),
                ),
                Positioned(
                  right: -14,
                  bottom: -40,
                  child: Text(
                    '”',
                    style: TextStyle(fontSize: 56, color: Brand.sand.withValues(alpha: 0.9), fontFamily: 'serif'),
                  ),
                ),
                Column(
                  children: [
                    const Text(
                      'قل هل يستوي الذين يعلمون والذين لا يعلمون',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(fontFamily: 'Amiri', fontSize: 30, color: Brand.gold, height: 1.7),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      "\"SAY, 'ARE THOSE WHO KNOW EQUAL TO THOSE WHO DO NOT KNOW?'\"",
                      textAlign: TextAlign.center,
                      style: agencyStyle(19, color: Brand.brownDark.withValues(alpha: 0.9), height: 1.45).copyWith(letterSpacing: 1.2),
                    ),
                    const SizedBox(height: 12),
                    Container(width: 64, height: 2, color: Brand.gold.withValues(alpha: 0.3)),
                    const SizedBox(height: 12),
                    Text(
                      "— The Holy Qur'an, Surah Az-Zumar (39:9)",
                      style: TextStyle(color: Brand.brown.withValues(alpha: 0.7), fontSize: 12, fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 48),
          Text('Join us in building a future shaped by knowledge and faith.', textAlign: TextAlign.center, style: agencyStyle(27, height: 1.15)),
        ],
      ),
    );
  }
}

class _Newsletter extends StatefulWidget {
  const _Newsletter();
  @override
  State<_Newsletter> createState() => _NewsletterState();
}

class _NewsletterState extends State<_Newsletter> {
  final _email = TextEditingController();
  bool _sending = false;
  String? _msg;
  bool _ok = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final e = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      setState(() => _msg = 'Please enter a valid email address.');
      return;
    }
    setState(() {
      _sending = true;
      _msg = null;
    });
    final r = await Forms.submit('newsletter', {'email': e, 'source': 'android-app'});
    if (!mounted) return;
    setState(() {
      _sending = false;
      _ok = r.ok;
      _msg = r.ok ? 'Thank you for subscribing! Please check your inbox.' : r.message;
      if (r.ok) _email.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Brand.brownDark,
      padding: const EdgeInsets.fromLTRB(24, 64, 24, 64),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: const Icon(Icons.mail_outline_rounded, color: Brand.gold, size: 30),
          ),
          const SizedBox(height: 24),
          Text('Stay Connected', style: agencyStyle(34, color: Colors.white)),
          const SizedBox(height: 16),
          Text(
            'Subscribe to our newsletter to receive updates on lectures, community programs, and opportunities to get involved.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 14, height: 1.6),
          ),
          const SizedBox(height: 36),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Enter your email address',
              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 14),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.1),
              contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(40),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(40),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(40),
                borderSide: const BorderSide(color: Brand.gold),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder()),
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('SUBSCRIBE', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 2, fontSize: 14)),
            ),
          ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                _msg!,
                textAlign: TextAlign.center,
                style: TextStyle(color: _ok ? Brand.gold : const Color(0xFFFCA5A5), fontSize: 13),
              ),
            ),
          const SizedBox(height: 24),
          Text('We respect your privacy. No spam, ever.', style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 10.5)),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.height});
  final double height;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    margin: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(20)),
  );
}

class _Greeting extends StatelessWidget {
  const _Greeting();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    child: Row(
      children: [
        Container(
          width: 46,
          height: 46,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Brand.brownDark.withValues(alpha: 0.08), blurRadius: 10)],
          ),
          child: Image.asset('assets/images/mark.png'),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Assalamu Alaikum', style: TextStyle(fontSize: 12, color: Brand.muted)),
              Text(
                'أهلاً وسهلاً',
                textDirection: TextDirection.rtl,
                style: TextStyle(fontFamily: 'Tajawal', fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: Brand.brownDark),
              ),
            ],
          ),
        ),
        RoundIconButton(icon: Icons.search_rounded, tooltip: 'Search', onTap: () => go(context, '/search')),
        const SizedBox(width: 10),
        ListenableBuilder(
          listenable: Push.instance,
          builder: (context, _) => RoundIconButton(icon: Icons.notifications_none_rounded, tooltip: 'Notifications', badge: Push.instance.unread > 0, onTap: () => go(context, '/notifications')),
        ),
      ],
    ),
  );
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.hero});
  final Map<String, dynamic> hero;

  @override
  Widget build(BuildContext context) {
    final image = '${hero['image'] ?? ''}'.isNotEmpty ? '${hero['image']}' : 'assets/images/heroes/home-main-hero.webp';
    final sub = '${hero['subtext'] ?? ''}';
    final headline = '${hero['headline'] ?? ''}'.trim();
    final lines = (headline.isNotEmpty ? headline : 'Where Education\nCreates Impact').split('\n');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 230,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Img(image, alignment: Alignment.topCenter),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x262B1D0D), Color(0x8C2B1D0D), Color(0xF22B1D0D)], stops: [0, 0.45, 1]),
                ),
              ),
              Positioned(
                top: 16,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
                  child: Text(
                    (sub.isNotEmpty ? sub : 'Al-Asad Education Foundation').toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.4),
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lines.first, style: agencyStyle(31, color: Colors.white, height: 1.02)),
                    if (lines.length > 1) Text(lines.sublist(1).join(' '), style: agencyStyle(31, color: Brand.gold, height: 1.02)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Lectures, books and programs, in one place.', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                        ),
                        Material(
                          color: Brand.gold,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => go(context, '/about'),
                            child: const SizedBox(width: 36, height: 36, child: Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContinueListening extends StatefulWidget {
  const _ContinueListening();
  @override
  State<_ContinueListening> createState() => _ContinueListeningState();
}

class _ContinueListeningState extends State<_ContinueListening> {
  ({AudioItem audio, double progress})? _last;

  @override
  void initState() {
    super.initState();
    Player.lastPlayed().then((v) {
      if (mounted) setState(() => _last = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final a = player.current ?? _last?.audio;
        if (a == null) return const SizedBox.shrink();
        final live = player.current != null;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Material(
            color: Brand.brownDark,
            borderRadius: BorderRadius.circular(24),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => pushFull(context, AudioPlayScreen(id: a.id, queue: live ? player.queue : null, item: a)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(width: 56, height: 56, child: Img(a.coverUrl)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            live ? 'NOW PLAYING' : 'CONTINUE LISTENING',
                            style: const TextStyle(color: Brand.gold, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.6),
                          ),
                          const SizedBox(height: 3),
                          SmartText(
                            a.title,
                            maxLines: 1,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          const SizedBox(height: 9),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: live
                                ? StreamBuilder<Duration>(
                                    stream: player.player.positionStream,
                                    builder: (context, snap) {
                                      final d = player.player.duration?.inMilliseconds ?? 0;
                                      return LinearProgressIndicator(
                                        value: d > 0 ? ((snap.data?.inMilliseconds ?? 0) / d).clamp(0.0, 1.0) : 0,
                                        minHeight: 4,
                                        color: Brand.gold,
                                        backgroundColor: Colors.white.withValues(alpha: 0.15),
                                      );
                                    },
                                  )
                                : LinearProgressIndicator(value: _last?.progress ?? 0, minHeight: 4, color: Brand.gold, backgroundColor: Colors.white.withValues(alpha: 0.15)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Material(
                      color: Brand.gold,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () async {
                          if (live) return player.toggle();
                          await player.playQueue([a], 0);
                          if (context.mounted && player.error != null) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(player.error!)));
                          }
                        },
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: StreamBuilder<bool>(
                            stream: player.player.playingStream,
                            builder: (context, snap) => Icon(live && (snap.data ?? false) ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 26),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickAccess extends StatelessWidget {
  const _QuickAccess();

  @override
  Widget build(BuildContext context) {
    const items = [
      ('Audios', Icons.headphones_outlined, '/media/audios'),
      ('Videos', Icons.videocam_outlined, '/media/videos'),
      ('Podcasts', Icons.mic_none_rounded, '/media/podcasts'),
      ('eBooks', Icons.menu_book_outlined, '/media/ebooks'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: Text('Quick Access', style: agencyStyle(23)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              for (final (label, icon, path) in items)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => go(context, path),
                      child: Column(
                        children: [
                          Container(
                            height: 66,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                            child: Center(child: Icon(icon, color: Brand.gold, size: 26)),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            label,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.brownDark),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Featured extends StatelessWidget {
  const _Featured({required this.c, required this.audios});
  final ContentStore c;
  final List<AudioItem> audios;

  @override
  Widget build(BuildContext context) {
    final video = c.list('videos').firstOrNull;
    final podcast = c.list('podcasts').firstOrNull;
    final audio = audios.firstOrNull;
    final ebook = c.list('ebooks').firstOrNull;
    final cards = <Widget>[
      if (video != null)
        _FeatureCard(
          label: 'Video',
          title: video.s('title'),
          image: youtubeThumb(video),
          onTap: () => push(context, VideoScreen(id: video.id)),
        ),
      if (audio != null)
        _FeatureCard(
          label: 'Audio',
          title: audio.title,
          image: audio.coverUrl,
          onTap: () => pushFull(context, AudioPlayScreen(id: audio.id)),
        ),
      if (podcast != null)
        _FeatureCard(
          label: 'Podcast',
          title: podcast.s('title'),
          image: youtubeThumb(podcast),
          onTap: () => push(context, PodcastPlayScreen(id: podcast.id)),
        ),
      if (ebook != null)
        _FeatureCard(
          label: 'eBook',
          title: ebook.s('title'),
          image: ebook.opt('coverUrl'),
          onTap: () => push(context, EbookScreen(id: ebook.id)),
        ),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
          child: Row(
            children: [
              Expanded(child: Text('Featured', style: agencyStyle(23))),
              GestureDetector(
                onTap: () => go(context, '/media'),
                child: const Text(
                  'See all',
                  style: TextStyle(fontSize: 12.5, color: Brand.muted, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 160,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: cards.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => cards[i],
          ),
        ),
      ],
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.label, required this.title, required this.image, required this.onTap});
  final String label;
  final String title;
  final String? image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        width: 220,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Img(image),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xE62B1D0D)], stops: [0.35, 1]),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label.toUpperCase(),
                    style: const TextStyle(color: Brand.gold, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.4),
                  ),
                  const SizedBox(height: 2),
                  SmartText(title, maxLines: 2, style: agencyStyle(19, color: Colors.white, height: 1.05)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LatestAudios extends StatelessWidget {
  const _LatestAudios({required this.audios});
  final List<AudioItem> audios;

  @override
  Widget build(BuildContext context) {
    if (audios.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 6),
          child: Row(
            children: [
              Expanded(child: Text('Latest Audios', style: agencyStyle(23))),
              GestureDetector(
                onTap: () => go(context, '/media/audios'),
                child: const Text(
                  'See all',
                  style: TextStyle(fontSize: 12.5, color: Brand.muted, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        for (final a in audios.take(4)) AudioRow(audio: a, queue: audios),
      ],
    );
  }
}

/// Home page placeholder while the first data loads.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Shimmer(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Bone(width: 46, height: 46, radius: 23),
              SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Bone(width: 90, height: 10), SizedBox(height: 7), Bone(width: 120, height: 14)]),
              Spacer(),
              Bone(width: 44, height: 44, radius: 22),
              SizedBox(width: 10),
              Bone(width: 44, height: 44, radius: 22),
            ],
          ),
          const SizedBox(height: 18),
          const Bone(height: 230, radius: 28),
          const SizedBox(height: 16),
          const Bone(height: 88, radius: 24),
          const SizedBox(height: 24),
          const Bone(width: 130, height: 20),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 4; i++)
                const Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 5),
                    child: Column(children: [Bone(height: 66, radius: 20), SizedBox(height: 8), Bone(width: 44, height: 10)]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          const Bone(width: 100, height: 20),
          const SizedBox(height: 12),
          const Row(
            children: [
              Expanded(child: Bone(height: 150, radius: 22)),
              SizedBox(width: 12),
              Expanded(child: Bone(height: 150, radius: 22)),
            ],
          ),
        ],
      ),
    ),
  );
}
