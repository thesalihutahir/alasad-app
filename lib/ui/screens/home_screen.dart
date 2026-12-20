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
        return SitePage(
          onRefresh: () => _load(force: true),
          children: [
            const OfflineNote(),
            if (home?['ticker'] is Map && (home!['ticker'] as Map)['enabled'] == true && '${(home['ticker'] as Map)['text'] ?? ''}'.isNotEmpty)
              _Ticker(ticker: Map<String, dynamic>.from(home['ticker'] as Map)),
            _Hero(hero: home?['hero'] is Map ? Map<String, dynamic>.from(home!['hero'] as Map) : const {}),
            const _IconNav(),
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
              child: _PillButton('Make a Donation', onTap: () => go(context, '/get-involved/donate')),
            ),
            if (show('showUpdates')) _Updates(items: _updates(c, home), loading: loading),
            _ActiveProgram(program: _program(c), loading: loading),
            if (show('showLectures') || show('showAudios'))
              _LatestMedia(
                showLectures: show('showLectures'),
                showAudios: show('showAudios'),
                video: c.list('videos').firstOrNull,
                podcast: c.list('podcasts').firstOrNull,
                audios: _audios(c, home),
                loading: loading,
              ),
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
    return items.take(3).toList();
  }

  List<Doc> _events(ContentStore c) {
    final list = c.list('events').where((e) => e['status'] == 'Upcoming').toList()
      ..sort((a, b) => (a.d('date') ?? DateTime(9999)).compareTo(b.d('date') ?? DateTime(9999)));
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
        child: Text('${ticker['text']}${link.isEmpty ? '' : '  →'}',
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.hero});
  final Map<String, dynamic> hero;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final image = '${hero['image'] ?? ''}'.isNotEmpty ? '${hero['image']}' : 'assets/images/heroes/home-main-hero.webp';
    final sub = '${hero['subtext'] ?? ''}';
    final headline = '${hero['headline'] ?? ''}';
    return SizedBox(
      height: (h * 0.6).clamp(500.0, 640.0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Img(image, alignment: Alignment.topCenter),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Color(0xE6000000), Color(0x66000000), Color(0x00000000)],
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 72,
            child: Column(
              children: [
                Text(
                  sub.isNotEmpty ? sub.toUpperCase() : 'WELCOME TO\nAL-ASAD EDUCATION FOUNDATION',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 2, height: 1.45, shadows: [Shadow(blurRadius: 6, color: Colors.black45)]),
                ),
                const SizedBox(height: 8),
                Text(
                  headline.isNotEmpty ? headline : 'Where Education\nCreates Impact',
                  textAlign: TextAlign.center,
                  style: agencyStyle(40, color: Brand.gold, height: 1.0).copyWith(shadows: const [Shadow(blurRadius: 6, color: Colors.black45)]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IconNav extends StatelessWidget {
  const _IconNav();

  @override
  Widget build(BuildContext context) {
    const items = [
      ('Programs', Icons.assignment_outlined, '/programs'),
      ('Media', Icons.smart_display_outlined, '/media'),
      ('Blogs', Icons.newspaper_outlined, '/blogs'),
      ('About', Icons.people_outline_rounded, '/about'),
    ];
    return Transform.translate(
      offset: const Offset(0, -24),
      child: Container(
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        padding: const EdgeInsets.fromLTRB(16, 32, 16, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final (label, icon, path) in items)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => go(context, path),
                child: Column(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(color: Brand.beige, shape: BoxShape.circle),
                      child: Icon(icon, color: Brand.brownDark, size: 24),
                    ),
                    const SizedBox(height: 10),
                    Text(label, style: agencyStyle(16)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Material(
          color: Brand.gold,
          shape: const StadiumBorder(),
          elevation: 6,
          shadowColor: Brand.gold.withValues(alpha: 0.4),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: SizedBox(width: double.infinity, height: 52, child: Center(child: Text(label, style: agencyStyle(21, color: Colors.white)))),
          ),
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
            Padding(padding: const EdgeInsets.all(24), child: Text('No updates available at the moment.', style: agencyStyle(19, color: Brand.lightGray)))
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF3F4F6))),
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
                        ? Container(color: const Color(0xFFF3F4F6), child: Center(child: Text('No Image', style: agencyStyle(17, color: Brand.lightGray))))
                        : Img(item.opt('_img')),
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: Brand.brownDark.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(20)),
                        child: Text((item.opt('category') ?? item.s('_cat')).toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1)),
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
                    Row(children: [
                      const Icon(Icons.calendar_today_outlined, size: 12, color: Brand.lightGray),
                      const SizedBox(width: 6),
                      Text('${dm.day} ${dm.month}', style: const TextStyle(fontSize: 12, color: Brand.lightGray)),
                    ]),
                    const SizedBox(height: 12),
                    SmartText(title,
                        textAlign: ar ? TextAlign.right : TextAlign.left,
                        style: ar
                            ? const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.25)
                            : agencyStyle(22, height: 1.1)),
                    const SizedBox(height: 12),
                    SmartText(excerpt.isEmpty ? 'Click to read more details...' : excerpt,
                        maxLines: 3,
                        textAlign: isArabic(excerpt) ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(fontSize: 14, color: Color(0xFF4B5563), height: 1.6)),
                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFFF9FAFB)),
                    const SizedBox(height: 14),
                    const Row(children: [
                      Text('READ MORE', style: TextStyle(color: Brand.gold, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2)),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, size: 12, color: Brand.gold),
                    ]),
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
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF9FAFB)))),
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
              child: const Text('No active programs found.', textAlign: TextAlign.center, style: TextStyle(color: Brand.lightGray)),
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
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xE6000000), Color(0x80000000), Color(0x00000000)]),
                        ),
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
                                child: Text('View Program Details', style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700, fontSize: 15)),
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

class _LatestMedia extends StatelessWidget {
  const _LatestMedia({required this.showLectures, required this.showAudios, required this.video, required this.podcast, required this.audios, required this.loading});
  final bool showLectures;
  final bool showAudios;
  final Doc? video;
  final Doc? podcast;
  final List<AudioItem> audios;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          const SectionTitle('Latest Media'),
          const SizedBox(height: 28),
          if (showLectures) ...[
            _MediaCard(
              doc: video,
              loading: loading,
              badge: 'VIDEO',
              badgeColor: const Color(0xFFDC2626),
              centerIcon: Icons.play_arrow_rounded,
              action: 'WATCH NOW',
              empty: 'No videos yet',
              onTap: video == null ? null : () => push(context, VideoScreen(id: video!.id)),
            ),
            _MediaCard(
              doc: podcast,
              loading: loading,
              badge: 'PODCAST',
              badgeColor: const Color(0xFF2563EB),
              centerIcon: Icons.mic_none_rounded,
              action: 'LISTEN NOW',
              empty: 'No podcasts yet',
              onTap: podcast == null ? null : () => push(context, PodcastPlayScreen(id: podcast!.id)),
            ),
          ],
          if (showAudios)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Brand.sand.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Brand.gold.withValues(alpha: 0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Container(width: 8, height: 8, decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Text('Latest Audios', style: agencyStyle(21)),
                  ]),
                  const SizedBox(height: 16),
                  if (loading)
                    for (var i = 0; i < 2; i++) Container(height: 88, margin: const EdgeInsets.only(bottom: 12), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)))
                  else if (audios.isEmpty)
                    const Padding(padding: EdgeInsets.all(16), child: Text('No audios available.', textAlign: TextAlign.center, style: TextStyle(color: Brand.lightGray, fontSize: 13)))
                  else
                    for (final a in audios) _MiniAudio(audio: a, all: audios),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFE5E7EB)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () => go(context, '/media/audios'),
                    child: const Text('OPEN AUDIO LIBRARY', style: TextStyle(color: Brand.brownDark, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 32),
          DashedButton('View All Media Resources', onTap: () => go(context, '/media')),
        ],
      ),
    );
  }
}

class _MediaCard extends StatelessWidget {
  const _MediaCard({required this.doc, required this.loading, required this.badge, required this.badgeColor, required this.centerIcon, required this.action, required this.empty, required this.onTap});
  final Doc? doc;
  final bool loading;
  final String badge;
  final Color badgeColor;
  final IconData centerIcon;
  final String action;
  final String empty;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final d = doc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF3F4F6))),
        child: d == null
            ? Container(
                height: 200,
                color: loading ? const Color(0xFFF3F4F6) : const Color(0xFFF9FAFB),
                alignment: Alignment.center,
                child: loading ? null : Text(empty, style: const TextStyle(color: Brand.lightGray)),
              )
            : InkWell(
                onTap: onTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(color: Colors.black, child: Opacity(opacity: 0.9, child: Img(d.opt('thumbnail')))),
                          Positioned(left: 12, top: 12, child: Tag(badge, color: badgeColor, filled: true, size: 10)),
                          Center(
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                              ),
                              child: Icon(centerIcon, color: Colors.white, size: 28),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SmartText(d.s('title'), style: isArabic(d.s('title')) ? const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Brand.brownDark) : agencyStyle(22)),
                          const SizedBox(height: 12),
                          SmartText(d.s('description'), maxLines: 2, style: const TextStyle(fontSize: 14, color: Color(0xFF4B5563), height: 1.5)),
                          const SizedBox(height: 16),
                          Row(children: [
                            Text(action, style: const TextStyle(color: Brand.gold, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2)),
                            const Icon(Icons.chevron_right_rounded, size: 14, color: Brand.gold),
                          ]),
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

class _MiniAudio extends StatelessWidget {
  const _MiniAudio({required this.audio, required this.all});
  final AudioItem audio;
  final List<AudioItem> all;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFF3F4F6))),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => push(context, AudioPlayScreen(id: audio.id)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 64, height: 64, child: Img(audio.coverUrl))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Tag(audio.category.isEmpty ? 'Audio' : audio.category, size: 9),
                        if (audio.fileSize.isNotEmpty) Text(audio.fileSize, style: const TextStyle(fontSize: 9.5, color: Brand.lightGray)),
                        Text(shortDate(audio.date), style: const TextStyle(fontSize: 9.5, color: Brand.lightGray)),
                      ]),
                      const SizedBox(height: 6),
                      SmartText(audio.title, maxLines: 2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.25)),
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
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE5E7EB))),
              child: Column(children: [
                const Icon(Icons.calendar_today_outlined, size: 36, color: Color(0xFFD1D5DB)),
                const SizedBox(height: 8),
                Text('No Upcoming Events', style: agencyStyle(20, color: Brand.lightGray)),
                const SizedBox(height: 4),
                const Text('Stay tuned for future announcements.', style: TextStyle(color: Brand.lightGray, fontSize: 13)),
              ]),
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
                child: Column(children: [
                  Text(dm.day, style: agencyStyle(30, height: 1)),
                  const SizedBox(height: 4),
                  Text(dm.month, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2, color: Brand.brownDark)),
                ]),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFF3F4F6))),
                child: Text((event.opt('category') ?? 'Event').toUpperCase(), style: const TextStyle(fontSize: 10, color: Brand.lightGray, fontWeight: FontWeight.w700, letterSpacing: 1)),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SmartText(event.s('title'), maxLines: 3, style: agencyStyle(25, height: 1.1)),
          const SizedBox(height: 10),
          Expanded(child: SmartText(event.s('description'), maxLines: 3, style: const TextStyle(fontSize: 13.5, color: Brand.gray, height: 1.5))),
          const Divider(color: Color(0xFFF3F4F6)),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(color: Brand.sand, shape: BoxShape.circle),
              child: const Icon(Icons.location_on_outlined, size: 14, color: Brand.gold),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(event.opt('location') ?? 'Venue details to be announced', style: const TextStyle(fontSize: 12, color: Brand.gray, height: 1.5))),
          ]),
          if (event.s('time').isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(children: [
              const SizedBox(width: 4),
              const Icon(Icons.access_time_rounded, size: 14, color: Brand.lightGray),
              const SizedBox(width: 12),
              Text(event.s('time'), style: const TextStyle(fontSize: 12, color: Brand.lightGray)),
            ]),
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
              Row(children: [
                Container(width: 32, height: 4, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: 12),
                Text(title, style: agencyStyle(32, color: Colors.white)),
              ]),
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
                          child: Column(children: [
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
                            Text(label, textAlign: TextAlign.center, style: agencyStyle(11, color: Colors.white.withValues(alpha: 0.85)).copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                          ]),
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
                Positioned(left: -14, top: -26, child: Text('“', style: TextStyle(fontSize: 56, color: Brand.sand.withValues(alpha: 0.9), fontFamily: 'serif'))),
                Positioned(right: -14, bottom: -40, child: Text('”', style: TextStyle(fontSize: 56, color: Brand.sand.withValues(alpha: 0.9), fontFamily: 'serif'))),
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
                    Text("— The Holy Qur'an, Surah Az-Zumar (39:9)",
                        style: TextStyle(color: Brand.brown.withValues(alpha: 0.7), fontSize: 12, fontStyle: FontStyle.italic)),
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
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(40), borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(40), borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(40), borderSide: const BorderSide(color: Brand.gold)),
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
              child: Text(_msg!, textAlign: TextAlign.center, style: TextStyle(color: _ok ? Brand.gold : const Color(0xFFFCA5A5), fontSize: 13)),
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
