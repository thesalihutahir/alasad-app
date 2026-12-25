import 'package:package_info_plus/package_info_plus.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:material_ui/material_ui.dart' as m show Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';

import '../app_scope.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/newsletter.dart';

/// "More" tab: everything that used to be in the side menu, plus settings.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    const explore = [
      ('Programs', Icons.track_changes_rounded, '/programs'),
      ('Blogs', Icons.article_outlined, '/blogs'),
      ('Events', Icons.event_outlined, '/events'),
      ('About us', Icons.groups_outlined, '/about'),
      ('Get involved', Icons.back_hand_outlined, '/get-involved'),
      ('Gallery', Icons.photo_library_outlined, '/media/gallery'),
    ];
    return SitePage(
      header: false,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(textDirection: TextDirection.ltr, children: [const Spacer(), Image.asset('assets/images/logo.png', height: 32)]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Container(
              color: Brand.brownDark,
              padding: const EdgeInsets.all(20),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    right: -50,
                    top: -50,
                    child: Container(
                      width: 150,
                      height: 150,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Brand.gold.withValues(alpha: 0.18)),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'SUPPORT OUR MISSION',
                        style: TextStyle(color: Brand.gold, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 2),
                      ),
                      const SizedBox(height: 4),
                      Text('Every gift educates\na child', style: agencyStyle(26, color: Colors.white, height: 1.05)),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                            onPressed: () => go(context, '/get-involved/donate'),
                            child: const Text('Donate now', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            ),
                            onPressed: () => go(context, '/get-involved/volunteer'),
                            child: const Text('Volunteer', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const _Label('Explore'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: LayoutBuilder(
            builder: (context, box) {
              final w = (box.maxWidth - 20) / 3;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (label, icon, path) in explore)
                    SizedBox(
                      width: w,
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => go(context, path),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(icon, color: Brand.gold, size: 22),
                                const SizedBox(height: 12),
                                Text(
                                  label,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Brand.brownDark),
                                ),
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
        ),
        const Padding(padding: EdgeInsets.fromLTRB(20, 22, 20, 0), child: NewsletterCard()),
        const _Label('App & help'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                children: [
                  ListenableBuilder(
                    listenable: downloads,
                    builder: (context, _) => SwitchListTile(
                      value: downloads.wifiOnly,
                      onChanged: downloads.setWifiOnly,
                      activeThumbColor: Colors.white,
                      activeTrackColor: Brand.gold,
                      secondary: const Icon(Icons.wifi_rounded, color: Brand.brown),
                      title: const Text('Download on Wi-Fi only', style: TextStyle(fontSize: 14, color: Brand.brownDark)),
                    ),
                  ),
                  const _Divider(),
                  ListTile(
                    leading: const Icon(Icons.translate_rounded, color: Brand.brown),
                    title: const Text('Language', style: TextStyle(fontSize: 14, color: Brand.brownDark)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(Lang.current.value.native, style: const TextStyle(fontSize: 13, color: Brand.muted)),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFFC3B8A8)),
                      ],
                    ),
                    onTap: () => _chooseLanguage(context),
                  ),
                  const _Divider(),
                  _Row(Icons.notifications_none_rounded, 'Notifications', () => go(context, '/notifications')),
                  const _Divider(),
                  _Row(Icons.mail_outline_rounded, 'Contact & team', () => go(context, '/contact')),
                  const _Divider(),
                  _Row(Icons.help_outline_rounded, 'FAQ', () => go(context, '/faq')),
                  const _Divider(),
                  _Row(Icons.shield_outlined, 'Terms & policies', () => go(context, '/terms-and-policies')),
                  const _Divider(),
                  _Row(Icons.privacy_tip_outlined, 'Privacy policy', () => openOnWebsite('/terms-and-policies#privacy')),
                  const _Divider(),
                  _Row(Icons.public_rounded, 'Open the website', () => openOnWebsite('/')),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Center(
          child: Text('Al-Asad Education Foundation · CAC/IT/8168079', style: TextStyle(fontSize: 11.5, color: Brand.muted)),
        ),
        const SizedBox(height: 4),
        const Center(child: _AppVersion()),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(fontSize: 10.5, letterSpacing: 2, fontWeight: FontWeight.w700, color: Brand.muted),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: Brand.brown),
    title: Text(label, style: const TextStyle(fontSize: 14, color: Brand.brownDark)),
    trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFFC3B8A8)),
    onTap: onTap,
  );
}

/// English, Hausa or Arabic for the app's menus and buttons. Lectures and
/// articles keep their own language.
Future<void> _chooseLanguage(BuildContext context) async {
  final picked = await showModalBottomSheet<AppLang>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsetsDirectional.fromSTEB(20, 18, 20, 6),
            child: Align(alignment: AlignmentDirectional.centerStart, child: Text('Language', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Brand.brownDark))),
          ),
          for (final l in AppLang.values)
            ListTile(
              title: m.Text(l.native, style: TextStyle(fontSize: 15, color: Brand.brownDark, fontFamily: l == AppLang.ar ? 'Tajawal' : null)),
              trailing: Lang.current.value == l ? const Icon(Icons.check_rounded, color: Brand.gold) : null,
              onTap: () => Navigator.pop(c, l),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (picked != null && picked != Lang.current.value) await Lang.set(picked);
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) => const Divider(height: 1, indent: 16, endIndent: 16, color: Color(0xFFF1EBE2));
}

/// "Version 1.0.0 (build 123)", so people can tell us which app they have.
class _AppVersion extends StatelessWidget {
  const _AppVersion();
  @override
  Widget build(BuildContext context) => FutureBuilder<PackageInfo>(
    future: PackageInfo.fromPlatform(),
    builder: (context, snap) {
      final i = snap.data;
      return Text(i == null ? '' : 'Version ${i.version} (build ${i.buildNumber})', style: const TextStyle(fontSize: 11, color: Brand.muted));
    },
  );
}
