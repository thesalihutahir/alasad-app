import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../config.dart';
import '../../data/content.dart';
import '../../data/models.dart';
import '../app_scope.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/smart_text.dart';
import 'blogs_screen.dart' show PostBody;

/// The three programme pillars, with the website's text.
enum Pillar {
  education(
    'Educational Support',
    'educational-support',
    'Nurturing minds through Qur’anic values, scholarships, and academic excellence initiatives.',
    'Building a generation grounded in faith, pursuing academic excellence, and equipped for the modern world.',
    'Cultivating Minds,\nNurturing Souls.',
    [
      'At Al-Asad Foundation, we view education not just as a means to a career, but as a divine trust. Our primary objective is to bridge the gap between traditional Islamic scholarship and modern academic requirements.',
      'We aim to produce Huffaz who are also leaders in professional fields: individuals who carry the light of the Quran in their hearts while serving humanity with competence.',
    ],
    [('500+', 'Students Enrolled'), ('30+', 'Huffaz Graduated'), ('100%', 'Commitment to Excellence')],
    ('Sponsor Knowledge', '"He who follows a path in pursuit of knowledge, Allah will make the path to Paradise easy for him."', 'Support Education', '/get-involved/donate'),
    Icons.school_outlined,
    'assets/images/heroes/programs-educational-support-hero.webp',
  ),
  community(
    'Community Development',
    'community-development',
    'Empowering society through welfare, hunger relief, and sustainable aid projects.',
    'Extending the mercy of Islam through tangible support, welfare, and humanitarian services to uplift the most vulnerable.',
    'Serving Humanity,\nStrengthening Bonds.',
    [
      'At Al-Asad Foundation, we believe that spiritual growth and physical well-being are inseparable. Our community development initiatives are designed to be the "hands and feet" of our faith, translating the Quranic injunctions of charity (Sadaqah) and brotherhood (Ukhuwwah) into concrete actions.',
      'Our primary objective is to eradicate hunger, provide clean water, and offer social safety nets for widows and orphans. We strive to build a resilient community where no neighbor sleeps hungry.',
    ],
    [('1000+', 'Meals Served'), ('50+', 'Widows Supported')],
    ('Be the Helping Hand', '"The best of people are those that bring most benefit to the rest of mankind."', 'Donate to Welfare', '/get-involved/donate'),
    Icons.volunteer_activism_outlined,
    'assets/images/heroes/programs-community-development-hero.webp',
  ),
  training(
    'Training & Innovation',
    'training-and-innovation',
    'Equipping the future generation with digital skills, workshops, and modern vocational training.',
    'Bridging the gap between traditional knowledge and modern skills to create self-reliant, future-ready leaders.',
    'Empowering Minds,\nBuilding Futures.',
    [
      'In a rapidly evolving world, religious education must be paired with practical capability. Our Training & Innovation programs are designed to equip students and community members with the digital, vocational, and entrepreneurial skills needed to thrive in the modern economy.',
      'We aim to foster a culture of self-reliance and innovation, ensuring that our graduates are not only spiritually grounded but also economically empowered contributors to society.',
    ],
    [('150+', 'Youths Trained'), ('10+', 'Workshops Held')],
    ('Partner for Impact', '"Do you have skills to share or resources to support our vocational training programs?"', 'Become a Partner', '/get-involved/partner-with-us'),
    Icons.lightbulb_outline_rounded,
    'assets/images/heroes/programs-training-innovation-hero.webp',
  );

  const Pillar(this.title, this.slug, this.blurb, this.tagline, this.headline, this.intro, this.stats, this.cta, this.icon, this.image);
  final String title;
  final String slug;
  final String blurb;
  final String tagline;
  final String headline;
  final List<String> intro;
  final List<(String, String)> stats;
  final (String, String, String, String) cta;
  final IconData icon;
  final String image;

  static Pillar? fromSlug(String s) => values.where((p) => p.slug == s).firstOrNull;
}

List<Doc> _programs(ContentStore c) => [...c.list('programs')]..sort((a, b) => (b.d('createdAt') ?? DateTime(0)).compareTo(a.d('createdAt') ?? DateTime(0)));

Color statusColor(String s) => switch (s) {
  'Active' => const Color(0xFF16A34A),
  'Upcoming' => const Color(0xFFD97706),
  _ => Brand.gray,
};

class ProgramsScreen extends StatefulWidget {
  const ProgramsScreen({super.key});
  @override
  State<ProgramsScreen> createState() => _ProgramsScreenState();
}

class _ProgramsScreenState extends State<ProgramsScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.load('programs');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final all = _programs(c);
        final recent = all.where((p) => p.s('status') == 'Active').take(4).toList();
        return SitePage(
          title: 'Programs',
          onRefresh: () => c.load('programs', force: true),
          children: [
            const OfflineNote(),
            const DarkHero(
              image: 'assets/images/heroes/programs-overview-hero.webp',
              badge: 'Our Initiatives',
              title: 'Impact & Outreach',
              subtitle: 'A holistic approach to serving humanity: building minds, supporting lives, and innovating for the future.',
            ),
            const SizedBox(height: 24),
            for (final p in Pillar.values) _PillarCard(pillar: p, count: all.where((x) => x.s('category') == p.title).length),
            const SizedBox(height: 20),
            const SectionTitle('Recent Initiatives', eyebrow: "What's happening now", size: 26),
            const SizedBox(height: 12),
            if (!c.has('programs'))
              const SkeletonList(count: 3, wide: true)
            else if (recent.isEmpty)
              const EmptyNote('No active programs at the moment.', icon: Icons.track_changes_rounded)
            else
              for (final p in recent) ProgramCard(program: p),
          ],
        );
      },
    );
  }
}

class _PillarCard extends StatelessWidget {
  const _PillarCard({required this.pillar, required this.count});
  final Pillar pillar;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: GestureDetector(
        onTap: () => push(context, PillarScreen(pillar: pillar)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: 180,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Img(pillar.image),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Color(0xEE432E16), Color(0x55432E16)]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Icon(pillar.icon, color: Colors.white, size: 19),
                          ),
                          const Spacer(),
                          if (count > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(20)),
                              child: Text(
                                '$count program${count == 1 ? '' : 's'}',
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      Text(pillar.title, style: agencyStyle(26, color: Colors.white)),
                      const SizedBox(height: 4),
                      Text(
                        pillar.blurb,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5, height: 1.4),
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
}

class ProgramCard extends StatelessWidget {
  const ProgramCard({super.key, required this.program, this.compact = false});
  final Doc program;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = program;
    final status = p.s('status');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => push(context, ProgramScreen(id: p.id)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact)
                SizedBox(
                  height: 170,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Img(p.opt('coverImage')),
                      Positioned(
                        left: 12,
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(20)),
                          child: Text(
                            p.s('category').toUpperCase(),
                            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: Brand.brownDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (status.isNotEmpty) _StatusDot(status),
                        const Spacer(),
                        Text(shortDate(p.d('createdAt')), style: const TextStyle(fontSize: 11, color: Brand.lightGray)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SmartText(p.s('title'), maxLines: 2, style: agencyStyle(22, height: 1.1)),
                    if (p.s('excerpt').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      SmartText(
                        p.s('excerpt'),
                        maxLines: compact ? 2 : 3,
                        style: const TextStyle(fontSize: 13, color: Brand.gray, height: 1.45),
                      ),
                    ],
                    if (p.s('location').isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.place_outlined, size: 14, color: Brand.gold),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              p.s('location'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Brand.gray),
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _StatusDot extends StatelessWidget {
  const _StatusDot(this.status);
  final String status;
  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c),
          ),
        ],
      ),
    );
  }
}

class PillarScreen extends StatefulWidget {
  const PillarScreen({super.key, required this.pillar});
  final Pillar pillar;
  @override
  State<PillarScreen> createState() => _PillarScreenState();
}

class _PillarScreenState extends State<PillarScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.load('programs');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    final pl = widget.pillar;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final mine = _programs(c).where((p) => p.s('category') == pl.title).toList();
        final active = mine.where((p) => p.s('status') == 'Active').toList();
        final other = mine.where((p) => p.s('status') != 'Active').toList();
        final lines = pl.headline.split('\n');
        return SitePage(
          title: pl.title,
          onRefresh: () => c.load('programs', force: true),
          children: [
            const OfflineNote(),
            DarkHero(image: pl.image, badge: 'Core Pillar', title: pl.title, subtitle: pl.tagline),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lines.first, style: agencyStyle(32, height: 1.0)),
                  if (lines.length > 1) Text(lines[1], style: agencyStyle(32, color: Brand.gold, height: 1.0)),
                  const SizedBox(height: 14),
                  for (final t in pl.intro)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(t, style: const TextStyle(fontSize: 14.5, height: 1.65, color: Color(0xFF4B5563))),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  for (final (n, l) in pl.stats)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                        child: Column(
                          children: [
                            Text(n, style: agencyStyle(30, color: Brand.gold)),
                            const SizedBox(height: 4),
                            Text(
                              l.toUpperCase(),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 9.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: Brand.brown),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            const SectionTitle('Active Initiatives', eyebrow: 'Current projects', size: 26),
            const SizedBox(height: 12),
            if (!c.has('programs'))
              const SkeletonList(count: 3, wide: true)
            else if (active.isEmpty)
              const EmptyNote('No active programs at the moment.', icon: Icons.track_changes_rounded)
            else
              for (final p in active) ProgramCard(program: p),
            if (other.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionTitle('Upcoming & Past', eyebrow: 'Archive & planning', size: 24),
              const SizedBox(height: 12),
              for (final p in other) ProgramCard(program: p, compact: true),
            ],
            const SizedBox(height: 16),
            _CtaCard(title: pl.cta.$1, quote: pl.cta.$2, label: pl.cta.$3, path: pl.cta.$4),
          ],
        );
      },
    );
  }
}

class _CtaCard extends StatelessWidget {
  const _CtaCard({required this.title, required this.quote, required this.label, required this.path});
  final String title;
  final String quote;
  final String label;
  final String path;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(26)),
        child: Column(
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: agencyStyle(28, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              quote,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13.5, height: 1.5, fontStyle: FontStyle.italic),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.gold, padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14), shape: const StadiumBorder()),
              onPressed: () => go(context, path),
              child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

class ProgramScreen extends StatefulWidget {
  const ProgramScreen({super.key, required this.id});
  final String id;
  @override
  State<ProgramScreen> createState() => _ProgramScreenState();
}

class _ProgramScreenState extends State<ProgramScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.load('programs');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final p = c.find('programs', widget.id);
        if (p == null) {
          return SitePage(
            title: 'Programs',
            children: [if (!c.has('programs')) const SkeletonPage() else const EmptyNote('This program could not be found.', icon: Icons.track_changes_rounded)],
          );
        }
        final status = p.s('status');
        final arabic = isArabic(p.s('title'));
        final related = _programs(c).where((x) => x.id != p.id && x.s('category') == p.s('category')).take(3).toList();
        return SitePage(
          title: 'Program',
          actions: [
            RoundIconButton(
              icon: Icons.ios_share_rounded,
              tooltip: 'Share',
              onTap: () => SharePlus.instance.share(ShareParams(text: '${p.s('title')}\n${AppConfig.siteUrl}/programs/${p.id}')),
            ),
          ],
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Img(p.opt('coverImage')),
                      Positioned(
                        left: 14,
                        bottom: 14,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(20)),
                              child: Text(
                                p.s('category').toUpperCase(),
                                style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (status.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: statusColor(status), borderRadius: BorderRadius.circular(20)),
                                child: Text(
                                  status.toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Directionality(
              textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SmartText(p.s('title'), style: agencyStyle(32, height: 1.05)),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (p.s('location').isNotEmpty) _Fact(Icons.place_outlined, p.s('location')),
                        if (p.s('beneficiaries').isNotEmpty) _Fact(Icons.groups_outlined, p.s('beneficiaries')),
                        if (p.d('createdAt') != null) _Fact(Icons.calendar_today_outlined, 'Published ${shortDate(p.d('createdAt'))}'),
                      ],
                    ),
                    if (p.s('excerpt').isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: const BorderDirectional(start: BorderSide(color: Brand.gold, width: 4)),
                        ),
                        child: Text(
                          p.s('excerpt'),
                          style: const TextStyle(fontSize: 14, height: 1.6, color: Color(0xFF4B5563), fontStyle: FontStyle.italic),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (p.s('content').isNotEmpty) PostBody(markdown: p.s('content'), arabic: arabic),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  if (status == 'Active') ...[
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Brand.gold,
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () => go(context, '/get-involved/donate'),
                        icon: const Icon(Icons.favorite_rounded, size: 18),
                        label: const Text('Donate', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Brand.brownDark,
                        minimumSize: const Size.fromHeight(52),
                        side: const BorderSide(color: Color(0xFFE5E7EB)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () => go(context, '/get-involved/volunteer'),
                      icon: const Icon(Icons.back_hand_outlined, size: 18),
                      label: const Text('Volunteer', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
            if (related.isNotEmpty) ...[
              const SizedBox(height: 32),
              const SectionTitle('Similar Initiatives', size: 24),
              const SizedBox(height: 12),
              for (final r in related) ProgramCard(program: r, compact: true),
            ],
          ],
        );
      },
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Brand.gold),
        const SizedBox(width: 5),
        Flexible(
          child: Text(text, style: const TextStyle(fontSize: 12, color: Brand.brown)),
        ),
      ],
    ),
  );
}
