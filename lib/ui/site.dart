// Building blocks that reproduce the website's mobile layout:
// header with menu button and logo, brown side menu, page heroes,
// section titles, dashed "View all" buttons, search and filter pills, footer.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import 'app_scope.dart';
import 'router.dart';
import 'theme.dart';
import 'widgets/mini_player.dart';
import 'widgets/smart_text.dart';

const agency = 'Agency';

TextStyle agencyStyle(double size, {Color color = Brand.brownDark, double height = 1.1}) =>
    TextStyle(fontFamily: agency, fontSize: size, color: color, height: height);

/// Image from the network with the website's fallback picture, or a bundled asset.
class Img extends StatelessWidget {
  const Img(this.src, {super.key, this.fit = BoxFit.cover, this.alignment = Alignment.center});

  final String? src;
  final BoxFit fit;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final s = src;
    const fallback = Image(image: AssetImage('assets/images/fallback.webp'), fit: BoxFit.cover);
    if (s == null || s.isEmpty) return fallback;
    if (s.startsWith('assets/')) return Image.asset(s, fit: fit, alignment: alignment);
    return CachedNetworkImage(
      imageUrl: s,
      fit: fit,
      alignment: alignment,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (_, _) => Container(color: const Color(0xFFF3EFE9)),
      errorWidget: (_, _, _) => fallback,
    );
  }
}

/// The page frame used by every screen: header, side menu, content, footer, mini player.
class SitePage extends StatelessWidget {
  const SitePage({super.key, required this.children, this.onRefresh, this.footer = true, this.background = Colors.white});

  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final bool footer;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: EdgeInsets.zero,
      children: [...children, if (footer) const SiteFooter()],
    );
    return Scaffold(
      backgroundColor: background,
      appBar: const SiteHeader(),
      drawer: const SiteDrawer(),
      body: onRefresh == null ? list : RefreshIndicator(color: Brand.gold, onRefresh: onRefresh!, child: list),
      bottomNavigationBar: const SafeArea(top: false, child: MiniPlayer()),
    );
  }
}

class SiteHeader extends StatelessWidget implements PreferredSizeWidget {
  const SiteHeader({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Material(
      color: Colors.white,
      elevation: 1.5,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 76,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _RoundButton(
                  icon: Icons.menu_rounded,
                  tooltip: 'Menu',
                  onTap: () => Scaffold.of(context).openDrawer(),
                ),
                if (canPop) ...[
                  const SizedBox(width: 8),
                  _RoundButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', light: true, onTap: () => Navigator.of(context).maybePop()),
                ],
                const SizedBox(width: 16),
                Expanded(
                  child: GestureDetector(
                    onTap: () => goHome(context),
                    child: Image.asset('assets/images/logo.png', height: 42, fit: BoxFit.contain, alignment: Alignment.centerRight),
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

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap, required this.tooltip, this.light = false});

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool light;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: light ? Brand.sand : Brand.brownDark,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 21, color: light ? Brand.brownDark : Colors.white)),
        ),
      ),
    );
  }
}

class NavItem {
  const NavItem(this.name, this.path, this.icon, [this.children = const []]);
  final String name;
  final String path;
  final IconData? icon;
  final List<NavItem> children;
}

/// Same sitemap as the website's mobile menu, plus the app's Downloads page.
const navItems = [
  NavItem('Home', '/', Icons.home_outlined),
  NavItem('About Us', '/about', Icons.info_outline_rounded),
  NavItem('Programs', '/programs', Icons.menu_book_outlined, [
    NavItem('Educational Support', '/programs/educational-support', null),
    NavItem('Community Development', '/programs/community-development', null),
    NavItem('Training & Innovation', '/programs/training-and-innovation', null),
  ]),
  NavItem('Multimedia', '/media', Icons.play_circle_outline_rounded, [
    NavItem('Videos', '/media/videos', null),
    NavItem('Audios', '/media/audios', null),
    NavItem('Podcasts', '/media/podcasts', null),
    NavItem('eBooks', '/media/ebooks', null),
    NavItem('Photo Gallery', '/media/gallery', null),
  ]),
  NavItem('Blogs', '/blogs', Icons.article_outlined, [
    NavItem('Articles', '/blogs/articles', null),
    NavItem('News & Updates', '/blogs/updates', null),
    NavItem('Research', '/blogs/research-and-publications', null),
  ]),
  NavItem('Get Involved', '/get-involved', Icons.favorite_border_rounded, [
    NavItem('Donate', '/get-involved/donate', null),
    NavItem('Volunteer', '/get-involved/volunteer', null),
    NavItem('Partner With Us', '/get-involved/partner-with-us', null),
  ]),
  NavItem('Contact', '/contact', Icons.mail_outline_rounded),
];

class SiteDrawer extends StatefulWidget {
  const SiteDrawer({super.key});

  @override
  State<SiteDrawer> createState() => _SiteDrawerState();
}

class _SiteDrawerState extends State<SiteDrawer> {
  String? _open;

  void _go(String path) {
    Navigator.of(context).pop();
    go(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final downloads = AppScope.of(context).downloads;
    return Drawer(
      width: 290,
      backgroundColor: Brand.brownDark,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 12, 18),
              child: Row(
                children: [
                  ColorFiltered(
                    colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                    child: Image.asset('assets/images/mark.png', height: 30),
                  ),
                  const SizedBox(width: 12),
                  Text('Menu', style: agencyStyle(22, color: Colors.white)),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: Colors.white.withValues(alpha: 0.7)),
                  ),
                ],
              ),
            ),
            Divider(color: Colors.white.withValues(alpha: 0.1), height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  GestureDetector(
                    onTap: () => _go('/search'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        children: [
                          Icon(Icons.search_rounded, size: 18, color: Colors.white.withValues(alpha: 0.5)),
                          const SizedBox(width: 10),
                          Text('Search...', style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 14)),
                        ],
                      ),
                    ),
                  ),
                  for (final item in navItems) ...[
                    _DrawerRow(
                      item: item,
                      expanded: _open == item.name,
                      onTap: () => _go(item.path),
                      onToggle: item.children.isEmpty ? null : () => setState(() => _open = _open == item.name ? null : item.name),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                      child: _open == item.name
                          ? Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 8),
                              child: Column(
                                children: [
                                  for (final c in item.children)
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () => _go(c.path),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(48, 10, 16, 10),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(color: Brand.gold.withValues(alpha: 0.7), shape: BoxShape.circle),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(c.name, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 14)),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Divider(color: Colors.white.withValues(alpha: 0.1), height: 1),
                  const SizedBox(height: 8),
                  ListenableBuilder(
                    listenable: downloads,
                    builder: (context, _) => _DrawerRow(
                      item: const NavItem('My Downloads', '/downloads', Icons.download_for_offline_outlined),
                      expanded: false,
                      trailing: downloads.saved.isEmpty ? null : '${downloads.saved.length}',
                      onTap: () => _go('/downloads'),
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: Colors.white.withValues(alpha: 0.1), height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Al-Asad Education Foundation',
                style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.4), fontFamily: 'monospace'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerRow extends StatelessWidget {
  const _DrawerRow({required this.item, required this.expanded, required this.onTap, this.onToggle, this.trailing});

  final NavItem item;
  final bool expanded;
  final VoidCallback onTap;
  final VoidCallback? onToggle;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Icon(item.icon, size: 20, color: Colors.white.withValues(alpha: 0.85)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(item.name, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14, letterSpacing: 0.3)),
            ),
            if (trailing != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(20)),
                child: Text(trailing!, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            if (onToggle != null)
              InkWell(
                onTap: onToggle,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: Colors.white.withValues(alpha: expanded ? 0.8 : 0.6),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SiteFooter extends StatelessWidget {
  const SiteFooter({super.key});

  static const quick = [
    ('Home', '/'),
    ('About Us', '/about'),
    ('Programs', '/programs'),
    ('Media Library', '/media'),
    ('Blogs & News', '/blogs'),
  ];
  static const involved = [
    ('Donate', '/get-involved/donate'),
    ('Volunteer', '/get-involved/volunteer'),
    ('Partner With Us', '/get-involved/partner-with-us'),
    ('Contact & Team', '/contact'),
    ('FAQ', '/faq'),
  ];

  @override
  Widget build(BuildContext context) {
    Widget col(String title, List<(String, String)> links) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: agencyStyle(21, color: Brand.gold)),
              const SizedBox(height: 18),
              for (final (label, path) in links)
                InkWell(
                  onTap: () => go(context, path),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14)),
                  ),
                ),
            ],
          ),
        );
    return Container(
      decoration: const BoxDecoration(
        color: Brand.brownDark,
        border: Border(top: BorderSide(color: Brand.gold, width: 4)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
      child: Column(
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [col('QUICK MENU', quick), col('GET INVOLVED', involved)]),
          const SizedBox(height: 32),
          Divider(color: Colors.white.withValues(alpha: 0.1)),
          const SizedBox(height: 32),
          Material(
            color: Colors.white.withValues(alpha: 0.1),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => openExternal('https://www.tiktok.com/@alasad_tv'),
              child: const SizedBox(width: 42, height: 42, child: Icon(Icons.music_note_rounded, size: 20, color: Colors.white70)),
            ),
          ),
          const SizedBox(height: 22),
          Text('Al-Asad Education Foundation', style: agencyStyle(17, color: Colors.white)),
          const SizedBox(height: 8),
          Text(
            '© ${DateTime.now().year} All rights reserved | CAC/IT/8168079',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => go(context, '/terms-and-policies'),
            child: Text('Terms & Policies', style: TextStyle(color: Brand.gold.withValues(alpha: 0.6), fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

/// Dark photo hero used on Media, Audios, Podcasts and Videos.
class DarkHero extends StatelessWidget {
  const DarkHero({super.key, required this.image, required this.title, this.badge, this.badgeIcon, this.subtitle, this.height = 220});

  final String image;
  final String title;
  final String? badge;
  final IconData? badgeIcon;
  final String? subtitle;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Img(image),
          Container(color: const Color(0xFF432E16).withValues(alpha: 0.82)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Brand.gold.withValues(alpha: 0.12),
                      border: Border.all(color: Brand.gold.withValues(alpha: 0.35)),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (badgeIcon != null) ...[Icon(badgeIcon, size: 12, color: Brand.gold), const SizedBox(width: 6)],
                        Text(badge!.toUpperCase(), style: const TextStyle(color: Brand.gold, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.6)),
                      ],
                    ),
                  ),
                Text(title, textAlign: TextAlign.center, style: agencyStyle(38, color: Colors.white, height: 1.0)),
                if (subtitle != null) ...[
                  const SizedBox(height: 10),
                  Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13.5, height: 1.45)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Light hero that fades into white, used on eBooks and Gallery.
class LightHero extends StatelessWidget {
  const LightHero({super.key, required this.image, required this.title, this.subtitle});

  final String image;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 190,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Img(image),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00FFFFFF), Color(0x66FFFFFF), Colors.white],
                    stops: [0, 0.45, 1],
                  ),
                ),
              ),
              Align(
                alignment: const Alignment(0, 0.75),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(title, textAlign: TextAlign.center, style: agencyStyle(40, height: 1.0)),
                ),
              ),
            ],
          ),
        ),
        Container(width: 64, height: 4, decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(4))),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 18, 32, 8),
            child: Text(subtitle!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF4B5563), fontSize: 13.5, height: 1.6)),
          ),
      ],
    );
  }
}

/// Section heading with optional small eyebrow, "View All" link and underline.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.eyebrow, this.action, this.onAction, this.subtitle, this.size = 30, this.padding = const EdgeInsets.fromLTRB(24, 0, 24, 0), this.divider = true, this.dot = false});

  final String title;
  final String? eyebrow;
  final String? action;
  final VoidCallback? onAction;
  final String? subtitle;
  final double size;
  final EdgeInsets padding;
  final bool divider;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.only(bottom: 14),
        decoration: divider ? BoxDecoration(border: Border(bottom: BorderSide(color: Brand.brownDark.withValues(alpha: 0.06)))) : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (eyebrow != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(eyebrow!.toUpperCase(), style: const TextStyle(color: Brand.gold, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2.2)),
                    ),
                  Row(
                    children: [
                      if (dot) ...[Container(width: 8, height: 8, decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle)), const SizedBox(width: 8)],
                      Flexible(child: Text(title, style: agencyStyle(size))),
                    ],
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(subtitle!, style: const TextStyle(color: Brand.gray, fontSize: 13)),
                    ),
                ],
              ),
            ),
            if (action != null)
              InkWell(
                onTap: onAction,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 4),
                  child: Row(
                    children: [
                      Text(action!, style: const TextStyle(color: Brand.gray, fontSize: 12.5)),
                      const Icon(Icons.chevron_right_rounded, size: 16, color: Brand.gray),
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

/// Full-width dashed "View all ..." button.
class DashedButton extends StatelessWidget {
  const DashedButton(this.label, {super.key, required this.onTap, this.margin = const EdgeInsets.symmetric(horizontal: 24)});

  final String label;
  final VoidCallback onTap;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedRRect(color: Brand.brownDark.withValues(alpha: 0.22)),
          child: SizedBox(
            width: double.infinity,
            height: 58,
            child: Center(child: Text(label, style: agencyStyle(19))),
          ),
        ),
      ),
    );
  }
}

class _DashedRRect extends CustomPainter {
  _DashedRRect({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRect old) => old.color != color;
}

/// Small uppercase label used for categories.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = Brand.gold, this.filled = false, this.size = 9.5});

  final String text;
  final Color color;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: filled ? color : null,
        border: filled ? null : Border.all(color: color.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(color: filled ? Colors.white : color, fontSize: size, fontWeight: FontWeight.w700, letterSpacing: 0.8),
      ),
    );
  }
}

/// "SEARCH" label + rounded search box, as on the media library pages.
class SearchBox extends StatelessWidget {
  const SearchBox({super.key, required this.hint, required this.onChanged, this.label = true});

  final String hint;
  final ValueChanged<String> onChanged;
  final bool label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label) const Padding(padding: EdgeInsets.only(bottom: 12), child: MicroLabel('Search')),
          TextField(
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 14, color: Brand.brownDark),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: Brand.lightGray, fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Brand.lightGray),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Brand.gold)),
            ),
          ),
        ],
      ),
    );
  }
}

class MicroLabel extends StatelessWidget {
  const MicroLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: const TextStyle(color: Brand.lightGray, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2));
}

/// "FILTER BY" + pills (selected pill is dark brown).
class FilterPills extends StatelessWidget {
  const FilterPills({super.key, required this.options, required this.selected, required this.onSelected, this.label = 'Filter by'});

  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 12), child: MicroLabel(label!)),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              for (final o in options)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onSelected(o),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: o == selected ? Brand.brownDark : Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: o == selected ? Brand.brownDark : const Color(0xFFF3F4F6)),
                      ),
                      child: Text(
                        o,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: o == selected ? FontWeight.w700 : FontWeight.w400,
                          color: o == selected ? Colors.white : const Color(0xFF4B5563),
                        ),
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

/// "Recent Uploads    ↑↓ Newest" row.
class ListHeader extends StatelessWidget {
  const ListHeader({super.key, required this.title, required this.newestFirst, required this.onToggle});

  final String title;
  final bool newestFirst;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return SectionTitle(
      title,
      action: newestFirst ? 'Newest' : 'Oldest',
      onAction: onToggle,
    );
  }
}

/// Horizontal list of square covers with a title beneath ("Featured Series").
class CoverRow extends StatelessWidget {
  const CoverRow({super.key, required this.items});

  final List<({String title, String? image, int count, VoidCallback onTap, IconData icon})> items;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 172,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, i) {
          final it = items[i];
          return GestureDetector(
            onTap: it.onTap,
            child: SizedBox(
              width: 158,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      height: 118,
                      width: 158,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Img(it.image),
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(4)),
                              child: Row(
                                children: [
                                  Icon(it.icon, size: 11, color: Colors.white),
                                  const SizedBox(width: 4),
                                  Text('${it.count}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SmartText(it.title, maxLines: 2, style: const TextStyle(fontSize: 13.5, color: Brand.brownDark, fontWeight: FontWeight.w600, height: 1.25)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Column(
        children: [
          Icon(icon, size: 36, color: const Color(0xFFD1D5DB)),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: agencyStyle(19, color: Brand.lightGray)),
        ],
      ),
    );
  }
}

/// Quiet notice shown when the app is showing saved content without internet.
class OfflineNote extends StatelessWidget {
  const OfflineNote({super.key});
  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => !store.offline
          ? const SizedBox.shrink()
          : Container(
              width: double.infinity,
              color: Brand.brownDark,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Row(
                children: [
                  const Icon(Icons.cloud_off_rounded, size: 16, color: Brand.gold),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('You are offline. Showing what is saved on this phone.',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5)),
                  ),
                ],
              ),
            ),
    );
  }
}
