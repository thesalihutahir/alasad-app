import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.load('leadership_members');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    const body = TextStyle(fontSize: 14.5, height: 1.7, color: Color(0xFF4B5563));
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final leaders = c.list('leadership_members').where((l) => l['visibility'] == null || l['visibility'] == 'Visible').toList();
        return SitePage(
          title: 'About us',
          onRefresh: () => c.load('leadership_members', force: true),
          children: [
            const DarkHero(
              image: 'assets/images/heroes/about-hero.webp',
              badge: 'Our Essence',
              title: 'Faith. Knowledge. Service.',
              subtitle: 'Building minds, nurturing character, and serving communities through Islamic education and purposeful action.',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('We Are More Than', style: agencyStyle(32, height: 1.0)),
                  Text('Just A Foundation.', style: agencyStyle(32, color: Brand.gold, height: 1.0)),
                  const SizedBox(height: 14),
                  const Text(
                    'Al-Asad Education Foundation is an Islamic educational and community-focused organisation established in the early 2000s, dedicated to the preservation, transmission, and practical application of authentic Islamic knowledge.',
                    style: body,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'From its beginnings as a modest learning circle, the foundation has grown into a structured platform for education, da‘wah, mentorship, and community development. Its work is rooted in the Qur’an and Sunnah, guided by scholarship, and driven by sincere service to society.',
                    style: body,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Al-Asad exists to nurture individuals who combine sound knowledge with upright character, and who contribute positively to their communities with wisdom, humility, and responsibility.',
                    style: body,
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(color: Brand.beige.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(18)),
                    child: Text('“Knowledge without character is a burden. Character without knowledge is blind.”', style: agencyStyle(21, color: Brand.brown, height: 1.25)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _MvCard(
                      title: 'Our Mission',
                      text: "Expanding access to knowledge through Qur'an-centered and community driven education that nurtures both mind and soul.",
                      icon: Icons.track_changes_rounded,
                      dark: true,
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: _MvCard(
                      title: 'Our Vision',
                      text: "To be a leading force in transforming education through Qur'an values, excellence in learning, and empowerment of communities.",
                      icon: Icons.visibility_outlined,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            _Chairman(),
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
            const Padding(
              padding: EdgeInsets.fromLTRB(28, 24, 28, 0),
              child: Text(
                '"Al-Asad Education Foundation continues its journey with humility, purpose, and trust in Allah, seeking to educate, uplift, and serve, today and for generations to come."',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, height: 1.6, color: Brand.brown, fontStyle: FontStyle.italic),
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
  const _MvCard({required this.title, required this.text, required this.icon, this.dark = false});
  final String title;
  final String text;
  final IconData icon;
  final bool dark;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: dark ? Brand.brownDark : Colors.white, borderRadius: BorderRadius.circular(22)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Brand.gold, size: 24),
        const SizedBox(height: 10),
        Text(title, style: agencyStyle(22, color: dark ? Colors.white : Brand.brownDark)),
        const SizedBox(height: 6),
        Text(text, style: TextStyle(fontSize: 12.5, height: 1.5, color: dark ? Colors.white.withValues(alpha: 0.8) : Brand.gray)),
      ],
    ),
  );
}

class _Chairman extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final q = TextStyle(fontSize: 13.5, height: 1.65, color: Colors.white.withValues(alpha: 0.82));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 240,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset('assets/images/sheikh2.webp', fit: BoxFit.cover, alignment: Alignment.topCenter),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00432E16), Brand.brownDark], stops: [0.45, 1]),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    bottom: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sheikh Goni Dr. Muneer', style: agencyStyle(26, color: Colors.white)),
                        const Text(
                          'Chairman, Al-Asad Foundation',
                          style: TextStyle(color: Brand.gold, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "FROM THE CHAIRMAN'S DESK",
                    style: TextStyle(color: Brand.gold, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.8),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '"Islamic education is not merely the transfer of information, it is the cultivation of hearts, minds, and conduct."',
                    style: agencyStyle(21, color: Colors.white, height: 1.25),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '"Al-Asad Education Foundation was established with the conviction that true reform begins with sound knowledge, sincere intention, and consistent action. Over the years, our efforts have remained focused on teaching Islam with depth, balance, and relevance, while addressing the real needs of people and communities."',
                    style: q,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '"We believe that education should inspire responsibility, humility, and service, not arrogance or division. Our work is a trust, and we remain committed to fulfilling it with integrity and excellence, seeking the pleasure of Allah above all."',
                    style: q,
                  ),
                  const SizedBox(height: 12),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'الشيخ منير جعفر',
                      style: TextStyle(fontFamily: 'Amiri', fontSize: 22, color: Brand.gold),
                    ),
                  ),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'HELP CENTRE',
                style: TextStyle(color: Brand.gold, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2.2),
              ),
              const SizedBox(height: 4),
              Text('Frequently Asked Questions', style: agencyStyle(34, height: 1.0)),
              const SizedBox(height: 8),
              const Text('Everything you need to know about our mission, programs, and how you can be part of the change.', style: TextStyle(color: Brand.gray, fontSize: 13.5, height: 1.5)),
            ],
          ),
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
        "Your privacy is critically important to us. It is Al-Asad Education Foundation's policy to respect your privacy regarding any information we may collect while operating our website.",
        'We only ask for personal information when we truly need it to provide a service (e.g., donation processing, volunteer registration, newsletter subscription).',
        'We collect it by fair and lawful means, with your knowledge and consent. We also let you know why we’re collecting it and how it will be used.',
        'We do not share any personally identifying information publicly or with third-parties, except when required to by law.',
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
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Terms & Policies', style: agencyStyle(36)),
              const SizedBox(height: 4),
              const Text('Last updated: December 2025', style: TextStyle(color: Brand.gray, fontSize: 12.5)),
            ],
          ),
        ),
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
                ],
              ),
            ),
          ),
      ],
    );
  }
}
