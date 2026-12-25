import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../../data/about_content.dart';
import '../../data/chairman_content.dart';
import '../../data/content.dart';
import '../app_scope.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/justified_text.dart';
import '../widgets/skeleton.dart';
import '../widgets/smart_text.dart';

// ---------------------------------------------------------------------------
// About
// ---------------------------------------------------------------------------

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});
  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  static const _values = [
    ('Iman (Faith)', 'Our work is grounded in sincere belief in Allah and adherence to the Qur’an and Sunnah.', Icons.favorite_outline_rounded),
    ('‘Ilm (Knowledge)', 'We uphold authentic learning, scholarly discipline, and intellectual honesty.', Icons.menu_book_outlined),
    ('Ihsan (Excellence)', 'We strive for excellence in teaching, organisation, and service, doing our work as an act of worship.', Icons.star_outline_rounded),
    ('Khidmah (Service)', 'We exist to serve, supporting individuals and communities with compassion and responsibility.', Icons.groups_outlined),
  ];

  String _lang = 'en';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load({bool force = false}) {
    final c = AppScope.of(context).content;
    return Future.wait([
      c.load('leadership_members', force: force),
      c.loadDoc('general_settings/about'),
      c.loadDoc('general_settings/partners'),
      c.loadDoc('general_settings/chairman'),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final leaders = c.list('leadership_members').where((l) => l['visibility'] == null || l['visibility'] == 'Visible').toList();
        final about = AboutContent.from(c.doc('general_settings/about'));
        final partners = partnerList(c.doc('general_settings/partners'));
        final t = about.lang(_lang);
        final rtl = _lang == 'ar';
        final dir = rtl ? TextDirection.rtl : TextDirection.ltr;
        final body = TextStyle(fontSize: rtl ? 18 : 15, height: rtl ? 1.85 : 1.68, color: const Color(0xFF4B5563), fontFamily: rtl ? 'Amiri' : null);
        return SitePage(
          title: 'About us',
          onRefresh: () => _load(force: true),
          children: [
            DarkHero(
              image: 'assets/images/heroes/about-hero.webp',
              badge: 'Who we are',
              title: about.lang('en').tagline,
              subtitle: 'An Islamic education and community foundation in ${about.location}, since the ${about.established}.',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: _LangTabs(value: _lang, onChanged: (v) => setState(() => _lang = v)),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              child: Directionality(
                key: ValueKey(_lang),
                textDirection: dir,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rtl ? 'قصتنا' : (_lang == 'ha' ? 'Labarinmu' : 'Our story'),
                            style: rtl ? const TextStyle(fontFamily: 'Tajawal', fontSize: 24, fontWeight: FontWeight.w800, color: Brand.brownDark) : agencyStyle(28, height: 1.05),
                          ),
                          if (_lang != 'en') ...[
                            const SizedBox(height: 2),
                            Text(t.tagline, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.gold, fontFamily: rtl ? 'Tajawal' : null)),
                          ],
                          const SizedBox(height: 12),
                          for (final para in t.paragraphs) ...[
                            JustifiedText(para, style: body, arabic: rtl),
                            const SizedBox(height: 13),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                      child: Builder(builder: (context) {
                        final f = about.factsFor(_lang, c.doc('general_settings/about'));
                        return SizedBox(width: double.infinity, child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                          children: switch (_lang) {
                            'ar' => [
                              _FactChip(Icons.history_rounded, f.established, label: 'التأسيس', rtl: true),
                              _FactChip(Icons.location_on_outlined, f.location, label: 'المقر', rtl: true),
                              _FactChip(Icons.verified_outlined, about.registration, label: 'التسجيل', rtl: true, ltrValue: true),
                            ],
                            'ha' => [
                              _FactChip(Icons.history_rounded, f.established, label: 'An kafa'),
                              _FactChip(Icons.location_on_outlined, f.location, label: 'Muna'),
                              _FactChip(Icons.verified_outlined, about.registration, label: 'Rajista'),
                            ],
                            _ => [
                              _FactChip(Icons.location_on_outlined, f.location),
                              _FactChip(Icons.history_rounded, 'Since the ${f.established}'),
                              _FactChip(Icons.verified_outlined, about.registration),
                            ],
                          },
                        ));
                      }),
                    ),
                    const SizedBox(height: 22),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          _MvCard(title: rtl ? 'رؤيتنا' : (_lang == 'ha' ? 'Hangen nesanmu' : 'Our Vision'), text: t.vision, icon: Icons.visibility_outlined, dark: true, rtl: rtl),
                          const SizedBox(height: 10),
                          _MvCard(title: rtl ? 'رسالتنا' : (_lang == 'ha' ? 'Manufarmu' : 'Our Mission'), text: t.mission, icon: Icons.explore_outlined, rtl: rtl),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                    SectionTitle(rtl ? 'ما نقوم به' : (_lang == 'ha' ? 'Abin da muke yi' : 'What we do'), size: 26),
                    const SizedBox(height: 14),
                    for (final (i, pillar) in t.pillars.indexed) _PillarCard(index: i, pillar: pillar, rtl: rtl),
                  ],
                ),
              ),
            ),
            if (about.photos.isNotEmpty) ...[
              const SizedBox(height: 18),
              SizedBox(
                height: 170,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: about.photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                      width: 230,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Img(about.photos[i].url),
                          if (about.photos[i].caption.isNotEmpty)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(12, 18, 12, 10),
                                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB3000000)])),
                                child: Text(about.photos[i].caption, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.35)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 32),
            _Chairman(data: ChairmanContent.from(c.doc('general_settings/chairman')), lang: _lang),
            const SizedBox(height: 32),
            const SectionTitle('The Values We Live By', eyebrow: 'Our DNA', size: 26),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.82,
                children: [
                  for (final (t, d, i) in _values)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(i, color: Brand.gold, size: 26),
                          const SizedBox(height: 10),
                          Text(t, style: agencyStyle(20)),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(d, style: const TextStyle(fontSize: 12, height: 1.45, color: Brand.gray)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            const SectionTitle('Our Leadership', size: 26),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Text(
                'Al-Asad Education Foundation is guided by scholars, educators, and professionals committed to Islamic ethics, transparency, and long-term impact. Leadership is exercised as responsibility, not privilege, with accountability to Allah and to the communities we serve.',
                style: TextStyle(fontSize: 13.5, height: 1.6, color: Brand.gray),
              ),
            ),
            if (!c.has('leadership_members'))
              const SkeletonList(count: 3)
            else if (leaders.isEmpty)
              const EmptyNote('Leadership profiles are currently being updated.', icon: Icons.groups_outlined)
            else
              for (final l in leaders)
                _PersonRow(name: l.s('name'), role: l.s('position'), bio: l.opt('bio') ?? 'Dedicated to serving the community through excellence and integrity.', image: l.opt('image')),
            const SizedBox(height: 28),
            const _QuranQuote(),
            if (partners.isNotEmpty) ...[
              const SizedBox(height: 30),
              const SectionTitle('Our Partners', size: 26),
              const SizedBox(height: 14),
              _Partners(partners: partners),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
              child: Text(
                about.lang(_lang).closing,
                textAlign: TextAlign.center,
                textDirection: dir,
                style: TextStyle(fontSize: rtl ? 16 : 13.5, height: rtl ? 1.8 : 1.6, color: Brand.brown, fontStyle: rtl ? FontStyle.normal : FontStyle.italic, fontFamily: rtl ? 'Amiri' : null),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Az-Zumar 39:9, which used to close the Home screen.
class _QuranQuote extends StatelessWidget {
  const _QuranQuote();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 20),
    padding: const EdgeInsets.fromLTRB(24, 30, 24, 26),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Brand.gold.withValues(alpha: 0.2)),
    ),
    child: Column(
      children: [
        const Icon(Icons.format_quote_rounded, color: Brand.beige, size: 34),
        const SizedBox(height: 6),
        const Text(
          'قُلْ هَلْ يَسْتَوِي الَّذِينَ يَعْلَمُونَ وَالَّذِينَ لَا يَعْلَمُونَ',
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: TextStyle(fontFamily: 'Amiri', fontSize: 22, color: Brand.gold, height: 1.8),
        ),
        const SizedBox(height: 14),
        Text(
          "\"Say, are those who know equal to those who do not know?\"",
          textAlign: TextAlign.center,
          style: agencyStyle(19, color: Brand.brownDark, height: 1.3),
        ),
        const SizedBox(height: 12),
        Container(width: 48, height: 2, color: Brand.gold.withValues(alpha: 0.3)),
        const SizedBox(height: 10),
        Text(
          "The Holy Qur'an, Surah Az-Zumar (39:9)",
          style: TextStyle(color: Brand.brown.withValues(alpha: 0.75), fontSize: 11.5, fontStyle: FontStyle.italic),
        ),
      ],
    ),
  );
}

class _MvCard extends StatelessWidget {
  const _MvCard({required this.title, required this.text, required this.icon, this.dark = false, this.rtl = false});
  final String title;
  final String text;
  final IconData icon;
  final bool dark;
  final bool rtl;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: dark ? Brand.brownDark : Colors.white, borderRadius: BorderRadius.circular(22)),
    child: Stack(
      children: [
        PositionedDirectional(
          end: -40,
          top: -40,
          child: Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Brand.gold.withValues(alpha: dark ? 0.15 : 0.1), width: 18)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: Brand.gold.withValues(alpha: dark ? 0.2 : 0.15), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: Brand.gold, size: 18),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: rtl
                    ? TextStyle(fontFamily: 'Tajawal', fontSize: 20, fontWeight: FontWeight.w800, color: dark ? Colors.white : Brand.brownDark)
                    : agencyStyle(22, color: dark ? Colors.white : Brand.brownDark),
              ),
              const SizedBox(height: 6),
              JustifiedText(
                text,
                arabic: rtl,
                style: TextStyle(fontSize: rtl ? 17 : 13.5, height: rtl ? 1.8 : 1.6, fontFamily: rtl ? 'Amiri' : null, color: dark ? Colors.white.withValues(alpha: 0.82) : Brand.brown),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _LangTabs extends StatelessWidget {
  const _LangTabs({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(40)),
    child: Row(
      children: [
        for (final (id, label) in aboutLangs)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: value == id ? Brand.brownDark : Colors.transparent, borderRadius: BorderRadius.circular(40)),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFamily: id == 'ar' ? 'Tajawal' : null,
                    color: value == id ? Colors.white : Brand.brown,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _FactChip extends StatelessWidget {
  const _FactChip(this.icon, this.value, {this.label, this.rtl = false, this.ltrValue = false});
  final IconData icon;
  final String value;
  final String? label;
  final bool rtl;
  final bool ltrValue;
  @override
  Widget build(BuildContext context) {
    final font = rtl ? 'Tajawal' : null;
    final size = rtl ? 13.0 : 11.5;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        children: [
          Icon(icon, size: 14, color: Brand.gold),
          const SizedBox(width: 6),
          if (label != null) ...[
            Text(label!, style: TextStyle(fontSize: size, fontFamily: font, color: Brand.muted)),
            const SizedBox(width: 5),
          ],
          Text(
            value,
            textDirection: ltrValue || !rtl ? TextDirection.ltr : TextDirection.rtl,
            style: TextStyle(fontSize: ltrValue ? 11.5 : size, fontWeight: FontWeight.w700, fontFamily: ltrValue ? null : font, color: Brand.brownDark),
          ),
        ],
      ),
    );
  }
}

class _PillarCard extends StatelessWidget {
  const _PillarCard({required this.index, required this.pillar, required this.rtl});
  final int index;
  final AboutPillar pillar;
  final bool rtl;
  static const _icons = [Icons.school_outlined, Icons.podcasts_rounded, Icons.volunteer_activism_outlined, Icons.auto_awesome_outlined, Icons.groups_outlined, Icons.lightbulb_outline_rounded];
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(color: Brand.beige, shape: BoxShape.circle),
          child: Icon(_icons[index % _icons.length], color: Brand.brownDark, size: 21),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pillar.title,
                style: rtl ? const TextStyle(fontFamily: 'Tajawal', fontSize: 17, fontWeight: FontWeight.w800, color: Brand.brownDark) : agencyStyle(20),
              ),
              const SizedBox(height: 4),
              Text(pillar.text, style: TextStyle(fontSize: rtl ? 16 : 13, height: rtl ? 1.75 : 1.5, color: Brand.gray, fontFamily: rtl ? 'Amiri' : null)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Partners extends StatelessWidget {
  const _Partners({required this.partners});
  final List<Partner> partners;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final p in partners)
              SizedBox(
                width: w,
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: p.url == null ? null : () => openExternal(p.url!),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 56,
                            child: p.logo != null
                                ? Img(p.logo, fit: BoxFit.contain)
                                : Center(child: Text(p.name.characters.first.toUpperCase(), style: agencyStyle(30, color: Brand.gold))),
                          ),
                          const SizedBox(height: 10),
                          Text(p.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.brownDark)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _Chairman extends StatelessWidget {
  const _Chairman({required this.data, required this.lang});
  final ChairmanContent data;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final t = data.textFor(lang);
    final ar = t.lang == 'ar';
    final dir = ar ? TextDirection.rtl : TextDirection.ltr;
    final quoteStyle = ar
        ? TextStyle(fontFamily: 'Amiri', fontSize: 20, height: 1.8, color: Colors.white.withValues(alpha: 0.95))
        : agencyStyle(19, color: Colors.white.withValues(alpha: 0.95), height: 1.3);
    final body = ar
        ? const TextStyle(fontFamily: 'Amiri', fontSize: 18, height: 1.85, color: Brand.gray)
        : const TextStyle(fontSize: 14.5, height: 1.7, color: Brand.gray);
    final url = data.photoUrl;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: Brand.brownDark,
              child: Stack(
                children: [
                  Positioned(
                    top: -60,
                    right: -60,
                    child: Container(
                      width: 192,
                      height: 192,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Brand.gold.withValues(alpha: 0.15), width: 20)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 92,
                              height: 112,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: Brand.gold.withValues(alpha: 0.5), width: 2),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: url == null
                                    ? Image.asset('assets/images/sheikh2.webp', fit: BoxFit.cover, alignment: Alignment.topCenter)
                                    : Img(url, alignment: Alignment.topCenter),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ChairmanContent.labels[t.lang]!.toUpperCase(),
                                    textDirection: dir,
                                    style: TextStyle(color: Brand.gold, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: ar ? 0 : 2.1),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(data.name, style: agencyStyle(22, color: Colors.white, height: 1.15)),
                                  const SizedBox(height: 4),
                                  Text(data.role, style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.65))),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (t.quote.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Directionality(
                            textDirection: dir,
                            child: Container(
                              padding: const EdgeInsetsDirectional.only(start: 14),
                              decoration: const BoxDecoration(border: BorderDirectional(start: BorderSide(color: Brand.gold, width: 2))),
                              child: Text(ar ? '«${t.quote}»' : '“${t.quote}”', style: quoteStyle),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < t.paragraphs.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    Directionality(textDirection: dir, child: JustifiedText(t.paragraphs[i], style: body, arabic: ar)),
                  ],
                  if (data.signature.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const Divider(height: 1, color: Color(0xFFEBE6DF)),
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(data.signature, textDirection: TextDirection.rtl, style: const TextStyle(fontFamily: 'Amiri', fontSize: 22, color: Brand.gold)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.name, required this.role, required this.bio, this.image});
  final String name;
  final String role;
  final String bio;
  final String? image;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(width: 72, height: 84, child: Img(image, alignment: Alignment.topCenter)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SmartText(name, style: agencyStyle(20)),
                if (role.isNotEmpty)
                  Text(
                    role.toUpperCase(),
                    style: const TextStyle(fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Brand.gold),
                  ),
                const SizedBox(height: 6),
                SmartText(bio, maxLines: 4, style: const TextStyle(fontSize: 12.5, height: 1.45, color: Brand.gray)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// FAQ
// ---------------------------------------------------------------------------

const _faqs = [
  (
    'General',
    [
      (
        'What is the primary mission of Al-Asad Foundation?',
        "Our mission is to expand access to knowledge through Qur'an-centered and community-driven education, bridging the gap between traditional Islamic sciences and modern learning.",
      ),
      ('Where is the foundation located?', 'Our headquarters are located in Katsina State, Nigeria. We operate various centers and outreach programs within the region.'),
      (
        'Is the foundation affiliated with any political group?',
        'No, Al-Asad Education Foundation is a non-partisan, non-governmental organization focused solely on education, spiritual development, and community welfare.',
      ),
    ],
  ),
  (
    'Donations & Zakat',
    [
      (
        'Is my donation Zakat eligible?',
        "Yes, we have a dedicated Zakat Fund. Please ensure you donate to the specific account labeled for Zakat or specify 'Zakat' in your transfer description so it is distributed strictly according to Shari'ah.",
      ),
      ('Can I donate anonymously?', "Absolutely. You can make a direct bank transfer without notifying us, or use 'Anonymous' when filling out our future online donation forms."),
      (
        'How are the funds utilized?',
        'We maintain a 100% transparency policy. Funds are allocated to scholarships, teacher salaries, facility maintenance, and welfare programs. An annual report is published for transparency.',
      ),
    ],
  ),
  (
    'Volunteering',
    [
      ('How can I join the volunteer team?', "You can apply through the 'Get Involved > Volunteer' page. Fill out the application form, and our team will review your skills and availability."),
      (
        'Do I need specific qualifications to volunteer?',
        'Not necessarily. While we need professionals (teachers, medics, tech), we also need general support for logistics and welfare distribution. Sincerity and dedication are the most important qualifications.',
      ),
      ('Can I volunteer remotely?', 'Yes! We have roles for graphic designers, content writers, and social media managers that can be done from anywhere.'),
    ],
  ),
  (
    'Educational Programs',
    [
      (
        "How do I enroll my child in the Ma'ahad?",
        'Enrollment forms are available at our administrative office. We typically admit new students at the beginning of the academic session in September.',
      ),
      ('Do you offer adult classes?', "Yes, we have weekend and evening classes tailored for adults who wish to learn Qur'an memorization, Tajweed, and Fiqh."),
    ],
  ),
];

class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key});
  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  String _q = '';
  String _cat = 'All';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final sections = [
      for (final (cat, items) in _faqs)
        if (_cat == 'All' || _cat == cat) (cat, items.where((i) => q.isEmpty || i.$1.toLowerCase().contains(q) || i.$2.toLowerCase().contains(q)).toList()),
    ].where((s) => s.$2.isNotEmpty).toList();
    return SitePage(
      title: 'FAQ',
      children: [
        const DarkHero(
          image: 'assets/images/heroes/faq-hero.webp',
          badge: 'Help centre',
          title: 'Questions & Answers',
          subtitle: 'Everything you need to know about our mission, programs, and how you can be part of the change.',
          height: 200,
        ),
        const SizedBox(height: 20),
        SearchBox(hint: 'Search for answers...', onChanged: (v) => setState(() => _q = v)),
        const SizedBox(height: 16),
        FilterPills(options: ['All', for (final s in _faqs) s.$1], selected: _cat, onSelected: (v) => setState(() => _cat = v), label: null),
        const SizedBox(height: 20),
        if (sections.isEmpty) const EmptyNote('No answers match your search.', icon: Icons.help_outline_rounded),
        for (final (cat, items) in sections) ...[
          Padding(padding: const EdgeInsets.fromLTRB(24, 8, 24, 8), child: MicroLabel(cat)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const Divider(indent: 16, endIndent: 16),
                    Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        iconColor: Brand.gold,
                        collapsedIconColor: Brand.lightGray,
                        title: Text(
                          items[i].$1,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Brand.brownDark, height: 1.35),
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [Text(items[i].$2, style: const TextStyle(fontSize: 13.5, height: 1.6, color: Color(0xFF4B5563)))],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 12),
        _HelpCard(),
      ],
    );
  }
}

class _HelpCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(24)),
      child: Column(
        children: [
          const Icon(Icons.chat_bubble_outline_rounded, color: Brand.gold, size: 28),
          const SizedBox(height: 10),
          Text('Still have questions?', style: agencyStyle(26, color: Colors.white)),
          const SizedBox(height: 6),
          Text(
            "Can't find the answer you're looking for? Our team is happy to help.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
            onPressed: () => go(context, '/contact'),
            child: const Text('Contact support', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Terms & policies
// ---------------------------------------------------------------------------

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const _sections = [
    (
      'Introduction',
      Icons.description_outlined,
      [
        'Welcome to the Al-Asad Education Foundation platform. By accessing our website, you agree to comply with these terms of service, all applicable laws and regulations, and agree that you are responsible for compliance with any applicable local laws.',
        'These terms apply to all visitors, users, and others who access or use the Service. If you do not agree with any of these terms, you are prohibited from using or accessing this site.',
      ],
    ),
    (
      'Privacy Policy',
      Icons.shield_outlined,
      [
        'This app needs no account. You can listen, watch and read without giving your name, email or phone number.',
        'Lectures you save, your likes and your settings stay on your phone. A like only adds one to the public count.',
        'If you turn on notifications, your phone gets a notification code with no name attached, so we can tell you about new lectures and lives.',
        'If the app runs into a problem, it may send a short error report (app version and the error) with no personal details.',
        'Comments show the name you type. Forms you send and donations through Paystack are handled as the full privacy policy explains.',
      ],
    ),
    (
      'Donation & Refund Policy',
      Icons.credit_card_rounded,
      [
        'All donations made to Al-Asad Education Foundation are utilized for the specific programs mentioned or for the general welfare of the community. We practice strict financial transparency and accountability in line with Islamic principles of Amanah (Trust).',
        'Refunds: Since donations are charitable contributions (Sadaqah/Zakat), they are generally non-refundable. However, if you have made an error in the amount or duplicate transaction, please contact us within 7 days. Refunds are processed at the discretion of the management after verification.',
      ],
    ),
    (
      'Intellectual Property',
      Icons.copyright_rounded,
      [
        "The materials on Al-Asad Education Foundation's website (including lectures, articles, audio, video, and imagery) are protected by copyright.",
        'Usage rights: permission is granted to temporarily download one copy of the materials for personal, non-commercial transitory viewing only. This is the grant of a license, not a transfer of title.',
      ],
    ),
    (
      'Contact Us',
      Icons.mail_outline_rounded,
      [
        'If you have any questions about our Terms and Policies, please do not hesitate to contact our legal and administrative team.',
        'info@alasadfoundation.org  ·  Mani Road, Katsina State, Nigeria.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SitePage(
      title: 'Terms & policies',
      children: [
        const DarkHero(image: 'assets/images/heroes/terms-policies-hero.webp', badge: 'Legal', title: 'Terms & Policies', subtitle: 'Last updated: December 2025', height: 180),
        const SizedBox(height: 20),
        for (var i = 0; i < _sections.length; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(_sections[i].$2, color: Brand.gold, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text('${i + 1}. ${_sections[i].$1}', style: agencyStyle(22))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final p in _sections[i].$3)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(p, style: const TextStyle(fontSize: 13.5, height: 1.65, color: Color(0xFF4B5563))),
                    ),
                  if (_sections[i].$1 == 'Privacy Policy')
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => openOnWebsite('/terms-and-policies#privacy'),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Read the full privacy policy'),
                        style: TextButton.styleFrom(foregroundColor: Brand.gold, padding: EdgeInsets.zero),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
