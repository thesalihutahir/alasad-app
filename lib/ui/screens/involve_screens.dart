import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';

import '../../data/content.dart';
import '../../services/forms.dart';
import '../app_scope.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/smart_text.dart';

// ---------------------------------------------------------------------------
// Shared form parts
// ---------------------------------------------------------------------------

InputDecoration _deco(String label, IconData icon) => InputDecoration(
  labelText: tr(label),
  prefixIcon: Icon(icon, size: 20, color: Brand.muted),
  filled: true,
  fillColor: Brand.sand,
  labelStyle: const TextStyle(color: Brand.muted, fontSize: 14),
  floatingLabelStyle: const TextStyle(color: Brand.gold),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: Brand.gold, width: 1.4),
  ),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
);

class _Field extends StatelessWidget {
  const _Field(this.c, this.label, this.icon, {this.lines = 1, this.keyboard, this.required = true});
  final TextEditingController c;
  final String label;
  final IconData icon;
  final int lines;
  final TextInputType? keyboard;
  final bool required;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 3,
      keyboardType: keyboard ?? (lines > 1 ? TextInputType.multiline : null),
      textCapitalization: keyboard == TextInputType.emailAddress ? TextCapitalization.none : TextCapitalization.sentences,
      decoration: _deco(required ? '$label *' : label, icon),
      validator: (v) {
        final t = (v ?? '').trim();
        if (required && t.isEmpty) return 'Please fill this in';
        if (keyboard == TextInputType.emailAddress && t.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(t)) return 'Enter a valid email';
        return null;
      },
    ),
  );
}

class _Select extends StatelessWidget {
  const _Select(this.label, this.icon, this.options, this.value, this.onChanged, {super.key, this.required = true});
  final String label;
  final IconData icon;
  final List<String> options;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool required;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: _deco(required ? '$label *' : label, icon),
      borderRadius: BorderRadius.circular(16),
      dropdownColor: Colors.white,
      items: [
        for (final o in options)
          DropdownMenuItem(
            value: o,
            child: Text(o, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
      validator: (v) => required && (v == null || v.isEmpty) ? 'Please choose one' : null,
    ),
  );
}

class _FormCard extends StatelessWidget {
  const _FormCard({required this.title, required this.subtitle, required this.children});
  final String title;
  final String subtitle;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Container(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: agencyStyle(28)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(fontSize: 13, color: Brand.gray, height: 1.45)),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    ),
  );
}

class _SubmitButton extends StatelessWidget {
  const _SubmitButton({required this.label, required this.busy, required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.brownDark,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      onPressed: busy ? null : onPressed,
      child: busy
          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
          : Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
    ),
  );
}

Future<bool> _send(BuildContext context, String form, Map<String, String> fields, {required String okTitle, required String okText}) async {
  final r = await Forms.submit(form, {
    for (final e in fields.entries)
      if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
  }, context: context);
  if (!context.mounted) return false;
  await showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      backgroundColor: Colors.white,
      icon: Icon(r.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: r.ok ? const Color(0xFF16A34A) : const Color(0xFFDC2626), size: 40),
      title: Text(r.ok ? okTitle : 'Not sent', style: agencyStyle(26), textAlign: TextAlign.center),
      content: Text(r.ok ? okText : r.message ?? 'Something went wrong. Please try again.', textAlign: TextAlign.center, style: const TextStyle(height: 1.5)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'Close',
            style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
  return r.ok;
}

class _Intro extends StatelessWidget {
  const _Intro({required this.points, required this.title});
  final String title;
  final List<(IconData, String, String)> points;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(title, style: agencyStyle(26)),
        ),
        for (final (i, t, d) in points)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: Brand.beige.withValues(alpha: 0.7), shape: BoxShape.circle),
                  child: Icon(i, color: Brand.gold, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark, fontSize: 14),
                      ),
                      Text(d, style: const TextStyle(color: Brand.gray, fontSize: 12.5, height: 1.4)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Get involved
// ---------------------------------------------------------------------------

class GetInvolvedScreen extends StatelessWidget {
  const GetInvolvedScreen({super.key});

  static const _actions = [
    (
      'Make a Donation',
      'Your Sadaqah and Zakat help us sustain our schools, feed the hungry, and spread beneficial knowledge to those who need it most.',
      Icons.favorite_rounded,
      Color(0xFFEF4444),
      'Donate now',
      '/get-involved/donate',
    ),
    (
      'Become a Volunteer',
      'Dedicate your time and skills. Whether you are a teacher, medic, engineer, or creative, your service matters to the Ummah.',
      Icons.groups_rounded,
      Color(0xFF3B82F6),
      'Join the team',
      '/get-involved/volunteer',
    ),
    (
      'Partner With Us',
      'Collaborate with us as an organization, corporate body, or institution to create larger scale impact and sustainable development.',
      Icons.handshake_rounded,
      Color(0xFF16A34A),
      'Collaborate',
      '/get-involved/partner-with-us',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SitePage(
      title: 'Get involved',
      children: [
        const DarkHero(
          image: 'assets/images/heroes/get-involved-overview-hero.webp',
          title: 'Get Involved',
          subtitle: '"The best of people are those that bring most benefit to the rest of mankind." Prophet Muhammad (SAW)',
        ),
        const SizedBox(height: 20),
        for (final (t, d, i, col, btn, path) in _actions)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => go(context, path),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(color: col.withValues(alpha: 0.1), shape: BoxShape.circle),
                            child: Icon(i, color: col, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(t, style: agencyStyle(24))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(d, style: const TextStyle(fontSize: 13, height: 1.55, color: Brand.gray)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            btn.toUpperCase(),
                            style: const TextStyle(fontSize: 11.5, letterSpacing: 1.4, fontWeight: FontWeight.w800, color: Brand.gold),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_forward_rounded, size: 16, color: Brand.gold),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        // No figures until the foundation confirms them (same as the website).
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(22)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Why support Al-Asad?', style: agencyStyle(23, color: Colors.white)),
                const SizedBox(height: 14),
                for (final (icon, title, text) in const [
                  (Icons.verified_user_outlined, 'Trust and accountability', 'You choose the fund your gift supports, and we use it for that purpose.'),
                  (Icons.public_rounded, 'Close to the community', 'Qur’an classes, Ramadan support, orphans, widows and skills training in Katsina.'),
                  (Icons.star_outline_rounded, 'Sadaqah Jariyah', 'Knowledge that keeps benefiting people is a reward that does not stop.'),
                ])
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                          child: Icon(icon, size: 20, color: Brand.gold),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(text, style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12.5, height: 1.45)),
                            ],
                          ),
                        ),
                      ],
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

// ---------------------------------------------------------------------------
// Volunteer
// ---------------------------------------------------------------------------

const _ngStates = [
  'Abia',
  'Adamawa',
  'Akwa Ibom',
  'Anambra',
  'Bauchi',
  'Bayelsa',
  'Benue',
  'Borno',
  'Cross River',
  'Delta',
  'Ebonyi',
  'Edo',
  'Ekiti',
  'Enugu',
  'FCT Abuja',
  'Gombe',
  'Imo',
  'Jigawa',
  'Kaduna',
  'Kano',
  'Katsina',
  'Kebbi',
  'Kogi', //
  'Kwara', 'Lagos', 'Nasarawa', 'Niger', 'Ogun', 'Ondo', 'Osun', 'Oyo', 'Plateau', 'Rivers', 'Sokoto', 'Taraba', 'Yobe', 'Zamfara',
];

class VolunteerScreen extends StatefulWidget {
  const VolunteerScreen({super.key});
  @override
  State<VolunteerScreen> createState() => _VolunteerScreenState();
}

class _VolunteerScreenState extends State<VolunteerScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _state = TextEditingController();
  final _exp = TextEditingController();
  String? _country;
  String? _ngState;
  String? _dept;
  String? _avail;
  bool _busy = false;
  int _reset = 0;

  static const _countries = ['Nigeria', 'Niger', 'Ghana', 'Cameroon', 'Chad', 'Benin', 'Togo', 'United Kingdom', 'United States', 'Saudi Arabia', 'Canada', 'Other'];
  static const _depts = ['Teaching & Education', 'Welfare & Distribution', 'Media & Content', 'Medical Team', 'Event Logistics', 'Tech & IT Support'];
  static const _avails = ['Weekends Only', 'Weekdays (Part-time)', 'Remote / Online', 'Flexible / Event based'];

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await _send(
      context,
      'volunteer',
      {
        'fullName': _name.text,
        'email': _email.text,
        'phone': _phone.text,
        'nationality': _country ?? '',
        'state': _country == 'Nigeria' ? (_ngState ?? '') : _state.text,
        'department': _dept ?? '',
        'availability': _avail ?? '',
        'experience': _exp.text,
      },
      okTitle: 'Jazakumullahu Khairan!',
      okText: 'Your application has been received. We will contact you soon.',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        for (final c in [_name, _phone, _email, _state, _exp]) {
          c.clear();
        }
        _country = _ngState = _dept = _avail = null;
        _reset++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SitePage(
      title: 'Volunteer',
      children: [
        const DarkHero(
          image: 'assets/images/heroes/get-involved-volunteer-hero.webp',
          title: 'Join the Khidmah',
          subtitle: '"The most beloved people to Allah are those who are most beneficial to people."',
        ),
        const _Intro(
          title: 'Why Volunteer?',
          points: [
            (Icons.school_outlined, 'Education Unit', 'Tutoring & mentoring.'),
            (Icons.volunteer_activism_outlined, 'Welfare & Aid', 'Food distribution & logistics.'),
            (Icons.work_outline_rounded, 'Professional Skills', 'Medical, Tech/IT, Legal, or Media support.'),
          ],
        ),
        Form(
          key: _form,
          child: _FormCard(
            title: 'Volunteer Application',
            subtitle: 'Volunteering with us is an act of worship (Ibadah). Fill out this form to join the team.',
            children: [
              _Field(_name, 'Full name', Icons.person_outline_rounded),
              _Field(_phone, 'Phone', Icons.phone_outlined, keyboard: TextInputType.phone),
              _Field(_email, 'Email', Icons.mail_outline_rounded, keyboard: TextInputType.emailAddress),
              _Select('Nationality', Icons.public_rounded, _countries, _country, (v) => setState(() => _country = v), key: ValueKey('c$_reset')),
              if (_country == 'Nigeria')
                _Select('State', Icons.place_outlined, _ngStates, _ngState, (v) => setState(() => _ngState = v), key: ValueKey('s$_reset'))
              else
                _Field(_state, 'State / City', Icons.place_outlined),
              _Select('Department', Icons.apartment_rounded, _depts, _dept, (v) => setState(() => _dept = v), key: ValueKey('d$_reset')),
              _Select('Availability', Icons.event_available_outlined, _avails, _avail, (v) => setState(() => _avail = v), key: ValueKey('a$_reset')),
              _Field(_exp, 'Experience', Icons.notes_rounded, lines: 3, required: false),
              _SubmitButton(label: 'Submit application', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Partner
// ---------------------------------------------------------------------------

class PartnerScreen extends StatefulWidget {
  const PartnerScreen({super.key});
  @override
  State<PartnerScreen> createState() => _PartnerScreenState();
}

class _PartnerScreenState extends State<PartnerScreen> {
  final _form = GlobalKey<FormState>();
  final _org = TextEditingController();
  final _person = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _msg = TextEditingController();
  String? _orgType;
  String? _country;
  String _type = 'Sponsorship';
  bool _busy = false;
  int _reset = 0;

  static const _orgTypes = ['Corporate Company', 'NGO / Non-Profit', 'Government Agency', 'Academic Institution', 'Start-up / SME', 'Community Group', 'Other'];
  static const _types = ['Sponsorship', 'CSR Project Implementation', 'Academic Collaboration', 'Technical Partnership', 'Event Sponsorship', 'Other'];
  static const _countries = {
    'Benin': '+229', 'Cameroon': '+237', 'Canada': '+1', 'China': '+86', 'Egypt': '+20', 'France': '+33', 'Germany': '+49', 'Ghana': '+233', 'India': '+91', 'Kenya': '+254', 'Malaysia': '+60', //
    'Niger': '+227', 'Nigeria': '+234', 'Qatar': '+974', 'Saudi Arabia': '+966', 'South Africa': '+27', 'Turkey': '+90', 'United Arab Emirates': '+971', 'United Kingdom': '+44', 'United States': '+1',
  };

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final dial = _countries[_country] ?? '';
    final ok = await _send(
      context,
      'partner',
      {
        'organization': _org.text,
        'orgType': _orgType ?? '',
        'contactPerson': _person.text,
        'email': _email.text,
        'country': _country ?? '',
        'type': _type,
        'message': _msg.text,
        'phone': '$dial ${_phone.text}'.trim(),
      },
      okTitle: 'Partnership Inquiry Sent!',
      okText: 'Thank you for your interest. Our team will review your proposal and contact you shortly.',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        for (final c in [_org, _person, _email, _phone, _msg]) {
          c.clear();
        }
        _orgType = _country = null;
        _type = 'Sponsorship';
        _reset++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SitePage(
      title: 'Partner with us',
      children: [
        const DarkHero(
          image: 'assets/images/heroes/get-involved-partner-hero.webp',
          title: 'Partner For Impact',
          subtitle: 'Collaborate with Al-Asad Foundation to amplify reach, empower communities, and build a lasting legacy.',
        ),
        const _Intro(
          title: 'Why Partner With Us?',
          points: [
            (Icons.verified_user_outlined, 'Structure & Credibility', 'Our established community trust ensures your resources are deployed effectively.'),
            (Icons.groups_outlined, 'Deep Community Reach', 'Grassroots networks where help is needed most, without middlemen.'),
            (Icons.trending_up_rounded, 'Measurable Impact', 'Clear reporting and media documentation on every milestone.'),
          ],
        ),
        Form(
          key: _form,
          child: _FormCard(
            title: 'Become a Partner',
            subtitle: 'Fill out the form for your organization. We will get back to you to schedule a meeting.',
            children: [
              _Field(_org, 'Organization name', Icons.business_rounded),
              _Select('Organization type', Icons.warehouse_outlined, _orgTypes, _orgType, (v) => setState(() => _orgType = v), required: false, key: ValueKey('o$_reset')),
              _Field(_person, 'Contact person', Icons.person_outline_rounded),
              _Field(_email, 'Email address', Icons.mail_outline_rounded, keyboard: TextInputType.emailAddress),
              _Select('Country', Icons.public_rounded, _countries.keys.toList(), _country, (v) => setState(() => _country = v), key: ValueKey('c$_reset')),
              _Field(_phone, 'WhatsApp number${_country == null ? '' : ' (${_countries[_country]})'}', Icons.phone_outlined, keyboard: TextInputType.phone),
              _Select('Partnership type', Icons.track_changes_rounded, _types, _type, (v) => setState(() => _type = v ?? _type), key: ValueKey('t$_reset')),
              _Field(_msg, 'Proposal / message', Icons.notes_rounded, lines: 4),
              _SubmitButton(label: 'Submit inquiry', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Donate
// ---------------------------------------------------------------------------

class DonateScreen extends StatefulWidget {
  const DonateScreen({super.key});
  @override
  State<DonateScreen> createState() => _DonateScreenState();
}

class _DonateScreenState extends State<DonateScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.load('donation_funds');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final funds = c.list('donation_funds').where((f) => f['status'] == 'Active' && f['visibility'] == 'Public').toList();
        return SitePage(
          title: 'Donate',
          onRefresh: () => c.load('donation_funds', force: true),
          children: [
            const OfflineNote(),
            const DarkHero(
              image: 'assets/images/heroes/get-involved-donate-hero.webp',
              badge: 'Save a life today',
              badgeIcon: Icons.favorite_rounded,
              title: 'Invest in Humanity.',
              subtitle: 'Your generosity fuels education, provides essential resources, and builds resilience in our communities.',
            ),
            const _Intro(
              title: 'How We Use Funds',
              points: [
                (Icons.verified_user_outlined, 'Secure & Transparent', 'Encrypted payment gateways and clear reporting on all fund usage.'),
                (Icons.public_rounded, 'Direct Impact', 'Administrative costs are covered separately, maximizing your gift.'),
                (Icons.pie_chart_outline_rounded, 'Community Focused', 'Rooted in local values, solving real problems for real people.'),
              ],
            ),
            const SectionTitle('Choose a Cause', subtitle: 'Select a fund to support, or contribute to our general mission.', size: 26),
            const SizedBox(height: 14),
            if (!c.has('donation_funds'))
              const SkeletonList(count: 2, wide: true)
            else if (funds.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                  child: Column(
                    children: [
                      const Icon(Icons.volunteer_activism_outlined, color: Brand.gold, size: 32),
                      const SizedBox(height: 10),
                      Text('No Active Online Campaigns', style: agencyStyle(22)),
                      const SizedBox(height: 6),
                      const Text(
                        'We do not have funds listed for online payment right now. Your support is still vital to our mission. Please reach out to us directly to make a contribution.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Brand.gray, fontSize: 13, height: 1.5),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(onPressed: () => go(context, '/contact'), child: const Text('Contact team to donate')),
                    ],
                  ),
                ),
              )
            else
              for (final f in funds) _FundCard(fund: f),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(24)),
                child: Row(
                  children: [
                    const Icon(Icons.card_giftcard_rounded, color: Brand.gold, size: 30),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Prefer in-kind donations?', style: agencyStyle(22, color: Colors.white)),
                          const SizedBox(height: 4),
                          Text('We gratefully accept food, clothing, stationery and other resources.', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5, height: 1.4)),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => go(context, '/contact'),
                      icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FundCard extends StatelessWidget {
  const _FundCard({required this.fund});
  final Doc fund;
  @override
  Widget build(BuildContext context) {
    final f = fund;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 160,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Img(f.opt('coverImage')),
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFF16A34A), borderRadius: BorderRadius.circular(20)),
                      child: const Text(
                        'ACTIVE FUND',
                        style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SmartText(f.s('title'), style: agencyStyle(24)),
                  if (f.s('tagline').isNotEmpty)
                    Text(
                      f.s('tagline'),
                      style: const TextStyle(color: Brand.gold, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  const SizedBox(height: 6),
                  SmartText(f.s('description'), maxLines: 4, style: const TextStyle(fontSize: 13, height: 1.5, color: Brand.gray)),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Brand.gold,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => openOnWebsite('/get-involved/donate/${f.id}'),
                    icon: const Icon(Icons.favorite_rounded, size: 18),
                    label: const Text('Donate now', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 6),
                  const Center(
                    child: Text('Payment opens securely on our website.', style: TextStyle(fontSize: 11, color: Brand.lightGray)),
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

// ---------------------------------------------------------------------------
// Contact
// ---------------------------------------------------------------------------

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});
  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _msg = TextEditingController();
  String? _subject;
  bool _busy = false;
  int _reset = 0;

  static const _subjects = ['General Inquiry', 'Media & Press', 'Volunteering', 'Donation Support', 'Other'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = AppScope.of(context).content;
    c.loadDoc('general_settings/contact_info');
    c.load('team_members');
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await _send(
      context,
      'contact',
      {'fullName': _name.text, 'email': _email.text, 'subject': _subject ?? '', 'message': _msg.text},
      okTitle: 'Message Sent!',
      okText: 'Thank you for reaching out. Our team will get back to you shortly.',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        for (final c in [_name, _email, _msg]) {
          c.clear();
        }
        _subject = null;
        _reset++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final info = c.doc('general_settings/contact_info') ?? const <String, dynamic>{};
        final lat = info.opt('mapLatitude') ?? '12.970758';
        final lng = info.opt('mapLongitude') ?? '7.636398';
        final socials = [
          (Icons.facebook_rounded, 'Facebook', info.s('facebook')),
          (Icons.alternate_email_rounded, 'X', info.s('twitter')),
          (Icons.camera_alt_outlined, 'Instagram', info.s('instagram')),
          (Icons.smart_display_outlined, 'YouTube', info.s('youtube')),
          (Icons.music_note_rounded, 'TikTok', info.opt('tiktok') ?? 'https://www.tiktok.com/@alasad_tv'),
          (Icons.send_rounded, 'Telegram', info.s('telegram')),
        ].where((s) => s.$3.length > 2).toList();
        final all = c.list('team_members');
        final team = [
          ...all.where((m) => m['primaryRole'] == 'Team Lead'),
          ...all.where((m) => m['primaryRole'] != 'Team Lead' && m['primaryRole'] != 'Esteemed Member'),
          ...all.where((m) => m['primaryRole'] == 'Esteemed Member'),
        ];
        return SitePage(
          title: 'Contact',
          children: [
            const DarkHero(
              image: 'assets/images/heroes/contact-hero.webp',
              badge: 'We are here to help',
              title: 'Get in Touch',
              subtitle: 'Have questions, want to get involved, or need media resources? We are here to listen and assist you.',
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    if (info.s('address').isNotEmpty)
                      _ContactTile(Icons.place_outlined, 'Office address', info.s('address'), () => openExternal('https://www.google.com/maps/search/?api=1&query=$lat,$lng')),
                    if (info.s('email').isNotEmpty) _ContactTile(Icons.mail_outline_rounded, 'Email', info.s('email'), () => openExternal('mailto:${info.s('email')}')),
                    if (info.s('phone').isNotEmpty) _ContactTile(Icons.phone_outlined, 'Phone', info.s('phone'), () => openExternal('tel:${info.s('phone').replaceAll(' ', '')}')),
                    if (info.isEmpty) const Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 2)),
                  ],
                ),
              ),
            ),
            if (socials.isNotEmpty) ...[
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    for (final (i, l, u) in socials)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          avatar: Icon(i, size: 18, color: Brand.gold),
                          label: Text(l),
                          onPressed: () => openExternal(u),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            Form(
              key: _form,
              child: _FormCard(
                title: 'Send us a Message',
                subtitle: 'For general inquiries, feedback, and non-urgent communication.',
                children: [
                  _Field(_name, 'Full name', Icons.person_outline_rounded),
                  _Field(_email, 'Email address', Icons.mail_outline_rounded, keyboard: TextInputType.emailAddress),
                  _Select('Subject', Icons.topic_outlined, _subjects, _subject, (v) => setState(() => _subject = v), key: ValueKey('s$_reset')),
                  _Field(_msg, 'Message', Icons.notes_rounded, lines: 4),
                  _SubmitButton(label: 'Send message', busy: _busy, onPressed: _submit),
                ],
              ),
            ),
            if (team.isNotEmpty) ...[
              const SizedBox(height: 32),
              const SectionTitle('Our Media Team', eyebrow: 'Behind the scenes', size: 26),
              const SizedBox(height: 14),
              SizedBox(
                height: 210,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: team.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final m = team[i];
                    final role = m.s('primaryRole');
                    return Container(
                      width: 150,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                      child: Column(
                        children: [
                          ClipOval(
                            child: SizedBox(width: 86, height: 86, child: Img(m.opt('image'), alignment: Alignment.topCenter)),
                          ),
                          const SizedBox(height: 10),
                          SmartText(
                            m.s('name'),
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark, fontSize: 13.5, height: 1.2),
                          ),
                          if (role.isNotEmpty && role != 'Esteemed Member')
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                role.toUpperCase(),
                                style: const TextStyle(fontSize: 9.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: Brand.gold),
                              ),
                            ),
                          if (m.s('responsibilities').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                m.s('responsibilities'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 11, color: Brand.gray),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile(this.icon, this.label, this.value, this.onTap);
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: Brand.beige.withValues(alpha: 0.7), shape: BoxShape.circle),
      child: Icon(icon, color: Brand.gold, size: 20),
    ),
    title: Text(
      label.toUpperCase(),
      style: const TextStyle(fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Brand.lightGray),
    ),
    subtitle: Text(value, style: const TextStyle(fontSize: 14, color: Brand.brownDark, height: 1.4)),
    trailing: const Icon(Icons.open_in_new_rounded, size: 16, color: Brand.lightGray),
  );
}
