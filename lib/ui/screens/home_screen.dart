import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/services/web/install.dart';
import 'package:alasad_app/l10n/text.dart';

import '../../data/about_content.dart';
import '../../data/content.dart';
import '../../data/models.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/smart_text.dart';
import 'audio_play_screen.dart';
import 'podcast_play_screen.dart';
import 'video_screen.dart';
import 'blogs_screen.dart' show BlogKind, Post, postsOf, openPost;
import '../widgets/media_row.dart';
import 'ebooks_screen.dart' show EbookScreen;
import 'live_screen.dart' show LiveStatus, NextLive;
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
  static const _cols = ['articles', 'news', 'research', 'videos', 'video_playlists', 'podcasts', 'podcast_shows', 'audios', 'audio_series', 'ebooks', 'ebook_collections', 'programs', 'events'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    final c = AppScope.of(context).content;
    await Future.wait([c.loadAll(_cols, force: force), c.loadDoc('general_settings/homepage'), c.loadDoc('general_settings/about'), c.loadDoc('general_settings/live')]);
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
                  if (shouldOfferInstall) const _InstallTip(),
                  const OfflineNote(),
                  if (LiveStatus.of(c.doc('general_settings/live')) case final live when live.active)
                    _LiveNow(title: live.title)
                  else if (LiveStatus.of(c.doc('general_settings/live')).next case final next?)
                    _ComingUp(next: next),
                  if (home?['ticker'] is Map && (home!['ticker'] as Map)['enabled'] == true && '${(home['ticker'] as Map)['text'] ?? ''}'.isNotEmpty)
                    _Ticker(ticker: Map<String, dynamic>.from(home['ticker'] as Map)),
                  _HeroCard(hero: hero),
                  const _ContinueListening(),
                  const _QuickAccess(),
                  if (show('showLectures') || show('showAudios')) _Featured(c: c, home: home),
                  if (show('showUpdates')) _LatestUpdates(c: c),
                  _ActivePrograms(programs: _programs(c)),
                  if (show('showEvents')) _UpcomingEvents(events: _events(c)),
                  _WhoWeAre(about: AboutContent.from(c.doc('general_settings/about'))),
                  const SizedBox(height: 8),
                ],
        );
      },
    );
  }

  List<Doc> _programs(ContentStore c) => c.list('programs').where((p) => p['status'] == 'Active').take(4).toList();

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

/// Shown while the foundation is live on Facebook; opens the live page.
/// iPhone (web) app opened in Safari: how to add it to the home screen, once per visit.
class _InstallTip extends StatefulWidget {
  const _InstallTip();
  @override
  State<_InstallTip> createState() => _InstallTipState();
}

class _InstallTipState extends State<_InstallTip> {
  static bool _closed = false;
  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 6, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Brand.line)),
        child: Row(
          children: [
            const Icon(Icons.ios_share_rounded, color: Brand.gold),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Install the app: tap Share, then "Add to Home Screen".', style: TextStyle(fontSize: 13, color: Brand.brownDark, height: 1.35)),
            ),
            IconButton(icon: const Icon(Icons.close_rounded, size: 18, color: Brand.muted), tooltip: tr('Close'), onPressed: () => setState(() => _closed = true)),
          ],
        ),
      ),
    );
  }
}

class _LiveNow extends StatelessWidget {
  const _LiveNow({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: Material(
          color: const Color(0xFF1C130A),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => go(context, '/live'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: const ShapeDecoration(color: Color(0xFFDC2626), shape: StadiumBorder()),
                    child: const Text('LIVE NOW', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(title.isEmpty ? 'We are live on Facebook' : title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700))),
                  const Text('Watch', style: TextStyle(color: Brand.gold, fontSize: 13, fontWeight: FontWeight.w800)),
                  const Icon(Icons.chevron_right_rounded, color: Brand.gold, size: 18),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ComingUp extends StatelessWidget {
  const _ComingUp({required this.next});
  final NextLive next;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => go(context, '/live'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: ShapeDecoration(color: Brand.gold.withValues(alpha: 0.12), shape: const StadiumBorder()),
                    child: const Text('COMING UP', style: TextStyle(color: Brand.gold, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (next.title.isNotEmpty) Text(next.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.brownDark, fontSize: 13, fontWeight: FontWeight.w700)),
                        Text(next.when(), maxLines: 1, style: const TextStyle(color: Brand.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Brand.gold, size: 18),
                ],
              ),
            ),
          ),
        ),
      );
}

class _Greeting extends StatelessWidget {
  const _Greeting();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    child: Row(
      // The logo stays on the right in every menu language.
      textDirection: TextDirection.ltr,
      children: [
                const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'أهلاً وسهلاً',
                textDirection: TextDirection.rtl,
                style: TextStyle(fontFamily: 'Tajawal', fontSize: 21, height: 1.3, fontWeight: FontWeight.w700, color: Brand.brownDark),
              ),
            ],
          ),
        ),
        RoundIconButton(icon: Icons.search_rounded, tooltip: tr('Search'), onTap: () => go(context, '/search')),
        const SizedBox(width: 10),
        ListenableBuilder(
          listenable: Push.instance,
          builder: (context, _) => RoundIconButton(icon: Icons.notifications_none_rounded, tooltip: tr('Notifications'), badge: Push.instance.unread > 0, onTap: () => go(context, '/notifications')),
        ),
        const SizedBox(width: 10),
        // The logo is Arabic, so it always sits on the right.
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
    // The headline in the menu language (admins can set headlineHa / headlineAr on the website),
    // else the English one, else the default in the menu language.
    final lang = Lang.current.value;
    final own = lang == AppLang.en ? '' : '${hero[lang == AppLang.ha ? 'headlineHa' : 'headlineAr'] ?? ''}'.trim();
    final headline = own.isNotEmpty ? own : '${hero['headline'] ?? ''}'.trim();
    final lines = (headline.isNotEmpty
            ? headline
            : switch (lang) {
                AppLang.en => 'Knowledge that\nServes the Community',
                AppLang.ha => 'Ilimi mai\nAmfanar da Al\'umma',
                AppLang.ar => 'علمٌ\nيخدم المجتمع',
              })
        .split('\n');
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
              onTap: () => openPlayer(context, a),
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
                          // Resume inside its series, so next/previous and Up next work.
                          final q = seriesQueue(AppScope.of(context).content, a);
                          await player.playQueue(q, q.indexWhere((x) => x.id == a.id).clamp(0, q.length - 1));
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

/// Admin-featured picks first, then the newest audio series, video playlist,
/// podcast show and eBook collection. Single newest items live in Latest Updates.
class _Featured extends StatelessWidget {
  const _Featured({required this.c, required this.home});
  final ContentStore c;
  final Doc? home;

  @override
  Widget build(BuildContext context) {
    final picks = home?['featured'] is Map ? Map<String, dynamic>.from(home!['featured'] as Map) : const <String, dynamic>{};
    final audioId = '${picks['audioId'] ?? ''}';
    final articleId = '${picks['articleId'] ?? ''}';
    final covers = {for (final s in c.list('audio_series')) s.s('title'): s.opt('cover')};
    final pickAudio = audioId.isEmpty ? null : c.find('audios', audioId);
    Post? pickPost;
    if (articleId.isNotEmpty) {
      final a = c.find('articles', articleId);
      final n = a == null ? c.find('news', articleId) : null;
      pickPost = a != null ? Post(BlogKind.article, a) : (n != null ? Post(BlogKind.news, n) : null);
    }
    final series = c.list('audio_series').firstOrNull;
    final playlist = c.list('video_playlists').firstOrNull;
    final show = c.list('podcast_shows').firstOrNull;
    final collection = c.list('ebook_collections').firstOrNull;
    final cards = <Widget>[
      if (pickAudio != null)
        _FeatureCard(
          kind: 'Featured audio',
          icon: Icons.headphones_rounded,
          title: pickAudio.s('title'),
          image: pickAudio.opt('thumbnail') ?? covers[pickAudio.s('series')],
          onTap: () => pushFull(context, AudioPlayScreen(id: pickAudio.id)),
        ),
      if (pickPost != null)
        _FeatureCard(kind: 'Featured read', icon: Icons.auto_stories_outlined, title: pickPost.title, image: pickPost.image, onTap: () => openPost(context, pickPost!)),
      if (series != null)
        _FeatureCard(kind: 'Audio series', icon: Icons.graphic_eq_rounded, title: series.s('title'), image: series.opt('cover'), onTap: () => go(context, '/media/audios/series/${series.id}')),
      if (playlist != null)
        _FeatureCard(kind: 'Video series', icon: Icons.play_circle_outline_rounded, title: playlist.s('title'), image: playlist.opt('cover'), onTap: () => go(context, '/media/videos/playlists/${playlist.id}')),
      if (show != null)
        _FeatureCard(kind: 'Podcast show', icon: Icons.mic_none_rounded, title: show.s('title'), image: show.opt('cover'), onTap: () => go(context, '/media/podcasts/shows/${show.id}')),
      if (collection != null)
        _FeatureCard(kind: 'eBook collection', icon: Icons.menu_book_rounded, title: collection.s('title'), image: collection.opt('cover'), onTap: () => go(context, '/media/ebooks/collections/${collection.id}')),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head('Featured', onSeeAll: () => go(context, '/media')),
        SizedBox(
          height: 236,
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
  const _FeatureCard({required this.kind, required this.icon, required this.title, required this.image, required this.onTap});
  final String kind;
  final IconData icon;
  final String title;
  final String? image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 176,
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(borderRadius: BorderRadius.circular(16), child: Img(image)),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: Icon(icon, size: 16, color: Brand.gold),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.toUpperCase(),
                      maxLines: 1,
                      style: const TextStyle(color: Brand.gold, fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1.2),
                    ),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 38,
                      child: SmartText(title, maxLines: 2, style: agencyStyle(17.5, height: 1.08)),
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

/// One entry of Latest Updates: the newest item of one content type.
class _Latest {
  const _Latest(this.type, this.icon, this.title, this.image, this.date, this.open, {this.audioId});
  final String? audioId;
  final String type;
  final IconData icon;
  final String title;
  final String? image;
  final DateTime? date;
  final void Function(BuildContext) open;
}

class _LatestUpdates extends StatelessWidget {
  const _LatestUpdates({required this.c});
  final ContentStore c;

  @override
  Widget build(BuildContext context) {
    DateTime? when(Doc d) => d.d('date') ?? d.d('createdAt');
    Doc? newest(String col) {
      final l = [...c.list(col)]..sort((a, b) => (when(b) ?? DateTime(0)).compareTo(when(a) ?? DateTime(0)));
      return l.firstOrNull;
    }

    final covers = {for (final s in c.list('audio_series')) s.s('title'): s.opt('cover')};
    final audio = newest('audios');
    final video = newest('videos');
    final podcast = newest('podcasts');
    final ebook = newest('ebooks');
    final items = <_Latest>[
      if (audio != null)
        _Latest('Audio', Icons.headphones_rounded, audio.s('title'), audio.opt('thumbnail') ?? covers[audio.s('series')], when(audio), (ctx) => pushFull(ctx, AudioPlayScreen(id: audio.id)), audioId: audio.id),
      if (video != null) _Latest('Video', Icons.play_arrow_rounded, video.s('title'), youtubeThumb(video), when(video), (ctx) => push(ctx, VideoScreen(id: video.id))),
      if (podcast != null)
        _Latest('Podcast', Icons.mic_none_rounded, podcast.s('title'), youtubeThumb(podcast), when(podcast), (ctx) => push(ctx, PodcastPlayScreen(id: podcast.id)), audioId: podcast.id),
      if (ebook != null) _Latest('eBook', Icons.menu_book_rounded, ebook.s('title'), ebook.opt('coverUrl'), ebook.d('createdAt'), (ctx) => push(ctx, EbookScreen(id: ebook.id))),
      for (final k in BlogKind.values)
        if (postsOf(c, k).firstOrNull case final p?) _Latest(k.label, k.icon, p.title, p.image, p.date, (ctx) => openPost(ctx, p)),
    ]..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head('Latest Updates', onSeeAll: () => go(context, '/media'), bottom: 6),
        for (final it in items)
          MediaRow(
            title: it.title,
            image: it.image,
            tag: it.type,
            date: slashDate(it.date),
            playingId: it.audioId,
            onTap: () => it.open(context),
            trailing: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: Brand.sand, shape: BoxShape.circle, border: Border.all(color: Brand.line)),
              child: Icon(it.icon, size: 17, color: Brand.gold),
            ),
          ),
      ],
    );
  }
}

/// Active programs: hidden entirely until one is published as Active.
class _ActivePrograms extends StatelessWidget {
  const _ActivePrograms({required this.programs});
  final List<Doc> programs;

  @override
  Widget build(BuildContext context) {
    if (programs.isEmpty) return const SizedBox.shrink();
    final single = programs.length == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head('Active Programs', onSeeAll: () => go(context, '/programs')),
        SizedBox(
          height: 278,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: single ? const NeverScrollableScrollPhysics() : null,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: programs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => LayoutBuilder(
              builder: (context, _) => SizedBox(
                width: single ? MediaQuery.sizeOf(context).width - 40 : 280,
                child: _ProgramCard(program: programs[i]),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({required this.program});
  final Doc program;

  @override
  Widget build(BuildContext context) {
    final p = program;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => go(context, '/programs/${p.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 132,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Img(p.opt('coverImage') ?? 'assets/images/heroes/programs-overview-hero.webp'),
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 7, color: Color(0xFF16A34A)),
                          SizedBox(width: 5),
                          Text('ACTIVE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1, color: Brand.brownDark)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (p.s('category').isNotEmpty)
                      Text(
                        p.s('category').toUpperCase(),
                        maxLines: 1,
                        style: const TextStyle(color: Brand.gold, fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1.2),
                      ),
                    const SizedBox(height: 3),
                    SmartText(p.s('title'), maxLines: 1, style: agencyStyle(20, height: 1.1)),
                    const SizedBox(height: 4),
                    Expanded(
                      child: SmartText(p.s('excerpt'), maxLines: 2, style: const TextStyle(fontSize: 12.5, height: 1.45, color: Brand.gray)),
                    ),
                    const Row(
                      children: [
                        Text('View program', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.brownDark)),
                        SizedBox(width: 4),
                        Icon(Icons.arrow_forward_rounded, size: 15, color: Brand.gold),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Upcoming events: hidden entirely until one is published as Upcoming.
class _UpcomingEvents extends StatelessWidget {
  const _UpcomingEvents({required this.events});
  final List<Doc> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head('Upcoming Events', onSeeAll: () => go(context, '/events'), bottom: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < events.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 82, color: Brand.border),
                  _EventRow(event: events[i]),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});
  final Doc event;

  @override
  Widget build(BuildContext context) {
    final dm = dayMonth(event.d('date'));
    final meta = [event.s('time'), event.opt('location') ?? 'Venue to be announced'].where((s) => s.isNotEmpty).join(' · ');
    return InkWell(
      onTap: () => go(context, '/events'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Row(
          children: [
            Container(
              width: 54,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(color: Brand.gold.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
              child: Column(
                children: [
                  Text(dm.day, style: agencyStyle(24, color: Brand.gold, height: 1)),
                  const SizedBox(height: 2),
                  Text(dm.month, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: Brand.brownDark)),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (event.s('category').isNotEmpty)
                    Text(
                      event.s('category').toUpperCase(),
                      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: Brand.muted),
                    ),
                  SmartText(event.s('title'), maxLines: 2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.25)),
                  const SizedBox(height: 3),
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Brand.lightGray)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Brand.lightGray),
          ],
        ),
      ),
    );
  }
}

/// "Who we are": the About summary, with a link to the full page.
class _WhoWeAre extends StatelessWidget {
  const _WhoWeAre({required this.about});
  final AboutContent about;

  @override
  Widget build(BuildContext context) {
    final en = about.lang('en');
    Widget chip(IconData icon, String label) => Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Brand.gold),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Brand.brownDark)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => go(context, '/about'),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('WHO WE ARE', style: TextStyle(color: Brand.gold, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 2)),
                const SizedBox(height: 4),
                Text(en.tagline, style: agencyStyle(23, height: 1.1)),
                const SizedBox(height: 8),
                Text(en.summary, maxLines: 6, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.65, color: Brand.gray)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    chip(Icons.location_on_outlined, about.location),
                    chip(Icons.history_rounded, 'Since the ${about.established}'),
                    Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(20)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('About us', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_forward_rounded, size: 13, color: Colors.white),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Section heading used across Home: Agency title with an optional "See all".
class _Head extends StatelessWidget {
  const _Head(this.title, {this.onSeeAll, this.bottom = 12});
  final String title;
  final VoidCallback? onSeeAll;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 26, 20, bottom),
    child: Row(
      children: [
        Expanded(child: Text(title, style: agencyStyle(23))),
        if (onSeeAll != null)
          GestureDetector(
            onTap: onSeeAll,
            child: const Text('See all', style: TextStyle(fontSize: 12.5, color: Brand.muted, fontWeight: FontWeight.w700)),
          ),
      ],
    ),
  );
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
