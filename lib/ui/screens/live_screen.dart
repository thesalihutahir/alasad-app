import 'dart:async';

import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';


/// The website's general_settings/live, read the same way as the website:
/// live only while `active` and started less than 8 hours ago.
class LiveStatus {
  const LiveStatus({required this.active, this.title = '', this.videoUrl = '', this.startedAt, this.portrait = false});
  final bool active;
  final String title;
  final String videoUrl;
  final DateTime? startedAt;
  final bool portrait;

  static LiveStatus of(Doc? d, [DateTime? now]) {
    if (d == null) return const LiveStatus(active: false);
    final started = d.d('startedAt');
    final fresh = started != null && (now ?? DateTime.now()).difference(started) < const Duration(hours: 8);
    final url = d.s('videoUrl');
    final okUrl = RegExp(r'^https://((www|m|web)\.)?(facebook\.com|fb\.watch)/').hasMatch(url) ? url : '';
    return LiveStatus(active: d['active'] == true && fresh, title: d.s('title'), videoUrl: okUrl, startedAt: started, portrait: d.s('orientation') == 'portrait');
  }
}


class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  LiveStatus? _live;
  String _page = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final c = AppScope.of(context).content;
    final results = await Future.wait([c.loadDoc('general_settings/live'), c.loadDoc('general_settings/contact_info')]);
    if (!mounted) return;
    final fb = results[1]?.s('facebook') ?? '';
    setState(() {
      _live = LiveStatus.of(results[0]);
      _page = RegExp(r'^https://(www\.|m\.)?facebook\.com/').hasMatch(fb) ? fb : '';
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _since(DateTime? t) {
    if (t == null) return '';
    final m = DateTime.now().difference(t).inMinutes.clamp(1, 100000);
    return m < 60 ? 'Started $m min ago' : 'Started ${m ~/ 60} h ${m % 60} min ago';
  }

  @override
  Widget build(BuildContext context) {
    final live = _live;
    return SitePage(
      onRefresh: _refresh,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: live == null
              ? Container(height: 320, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(28)))
              : live.active
                  ? _onAir(live)
                  : _offAir(),
        ),
      ],
    );
  }

  Widget _onAir(LiveStatus live) {
    final pageEmbed = _page.isEmpty
        ? ''
        : 'https://www.facebook.com/plugins/page.php?href=${Uri.encodeComponent(_page)}&tabs=timeline&width=500&height=700&small_header=true&adapt_container_width=true&hide_cover=true';
    final Widget frame = live.videoUrl.isNotEmpty
        ? _FacebookPlayer(key: ValueKey(live.videoUrl), src: 'https://www.facebook.com/plugins/video.php?href=${Uri.encodeComponent(live.videoUrl)}&show_text=false&autoplay=true&mute=true&width=1280')
        : pageEmbed.isNotEmpty
            ? _FacebookPlayer(key: ValueKey(pageEmbed), src: pageEmbed)
            : Stack(
                fit: StackFit.expand,
                children: [
                  const Opacity(opacity: 0.45, child: Image(image: AssetImage('assets/images/sheikh2.webp'), fit: BoxFit.cover)),
                  const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xB3000000), Color(0x33000000), Color(0x66000000)]))),
                  Center(child: Text('The live will appear here in a moment.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14, fontWeight: FontWeight.w700))),
                ],
              );
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: ColoredBox(
        color: const Color(0xFF1C130A),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  const _LiveBadge(),
                  const Spacer(),
                  Text(_since(live.startedAt), style: const TextStyle(color: Colors.white60, fontSize: 12)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(live.title.isEmpty ? 'We are live' : live.title, style: agencyStyle(16, color: Colors.white, height: 1.35)),
            ),
            if (live.videoUrl.isEmpty && pageEmbed.isNotEmpty)
              SizedBox(height: 560, child: ColoredBox(color: Colors.white, child: frame))
            else if (live.portrait)
              Center(child: SizedBox(height: MediaQuery.sizeOf(context).height * 0.7, child: AspectRatio(aspectRatio: 9 / 16, child: ColoredBox(color: Colors.black, child: frame))))
            else
              AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(color: Colors.black, child: frame)),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _offAir() => Container(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 40),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: Brand.gold.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: const Icon(Icons.sensors_rounded, color: Brand.gold, size: 26),
            ),
            const SizedBox(height: 16),
            Text('We are not live right now', textAlign: TextAlign.center, style: agencyStyle(28)),
            const SizedBox(height: 12),
            const Text(
              'When a lecture or programme goes live, you can watch it right here. Keep notifications on to hear when we start.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Brand.brown, fontSize: 14, height: 1.6),
            ),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                _Pill(label: 'Past lectures', icon: Icons.play_circle_outline_rounded, color: Brand.brownDark, onTap: () => go(context, '/media/videos')),
              ],
            ),
          ],
        ),
      );
}

class _LiveBadge extends StatefulWidget {
  const _LiveBadge();
  @override
  State<_LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<_LiveBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: const ShapeDecoration(color: Color(0xFFDC2626), shape: StadiumBorder()),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeTransition(
              opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
              child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
            ),
            const SizedBox(width: 7),
            const Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
          ],
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.icon, required this.color, required this.onTap});
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 17),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      );
}

/// Facebook's own player (or Page feed) shown inside the app; needs internet.
class _FacebookPlayer extends StatefulWidget {
  const _FacebookPlayer({super.key, required this.src});
  final String src;
  @override
  State<_FacebookPlayer> createState() => _FacebookPlayerState();
}

class _FacebookPlayerState extends State<_FacebookPlayer> {
  late final WebViewController _web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(Colors.black)
    ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: (r) {
      // Stay on the player; anything else (a tap on the Page name) opens outside the app.
      if (r.url.startsWith('https://www.facebook.com/plugins/')) return NavigationDecision.navigate;
      openExternal(r.url);
      return NavigationDecision.prevent;
    }))
    ..loadRequest(Uri.parse(widget.src));

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _web);
}
