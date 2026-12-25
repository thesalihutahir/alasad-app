import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/shell.dart' show NavBar, NavTab;
import '../../ui/theme.dart';
import '../../update/update_check.dart';
import '../admin_push.dart';
import '../recordings.dart';
import 'content_screen.dart';
import 'home_screen.dart';
import 'inbox_screen.dart';
import 'kit.dart' show pushFull, confirm;
import 'live_screen.dart' show LiveControlScreen;

import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import 'more_screen.dart';
import 'scope.dart';

/// Four tabs (Home, Content, Inbox, More), each with its own page stack,
/// under the same floating pill nav bar as the public app.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  static AdminShellState? maybeOf(BuildContext context) => context.findAncestorStateOfType<AdminShellState>();

  @override
  State<AdminShell> createState() => AdminShellState();
}

class AdminShellState extends State<AdminShell> with WidgetsBindingObserver {
  int index = 0;
  final _keys = List.generate(4, (_) => GlobalKey<NavigatorState>());
  final _content = GlobalKey<ContentScreenState>();
  final _inbox = GlobalKey<InboxScreenState>();

  late final List<Widget> _roots = [const HomeScreen(), ContentScreen(key: _content), InboxScreen(key: _inbox), const MoreScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => AdminScope.read(context).attention().catchError((_) => <String, int>{}));
    // Every release is required: check on launch and whenever the app comes back.
    WidgetsBinding.instance.addObserver(this);
    AdminPush.instance.attach(_openAlert);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) checkForUpdate(context, app: 'admin', force: true);
    });
    // A recording that is not in the Gallery yet (left by a crash, or from an older version) goes there now.
    Future.delayed(const Duration(seconds: 4), Recordings.backupAll);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) checkForUpdate(context, app: 'admin');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void select(int i) {
    if (i == index) _keys[i].currentState?.popUntil((r) => r.isFirst);
    setState(() => index = i);
  }

  /// Opens the Content tab on a type (e.g. from Home's quick actions).
  void openContent(String collection, {bool create = false}) {
    _keys[1].currentState?.popUntil((r) => r.isFirst);
    setState(() => index = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) => _content.currentState?.show(collection, create: create));
  }

  /// A tapped phone alert: open what it is about.
  Future<void> _openAlert(String kind, String id) async {
    if (!mounted) return;
    final data = AdminScope.read(context);
    if (kind == 'site_down' || kind == 'site_up') {
      // The website's monitor: the site stopped answering (or is back).
      final down = kind == 'site_down';
      final open = await confirm(
        context,
        title: down ? 'The website is not answering' : 'The website is back',
        message: down ? 'Our check could not open alasadfoundation.org. Visitors may see an error. Open it to see for yourself.' : 'alasadfoundation.org is answering again.',
        action: 'Open the website',
      );
      if (open) await launchUrl(Uri.parse(AppConfig.siteUrl), mode: LaunchMode.externalApplication);
      return;
    }
    if (kind.startsWith('live')) {
      // A planned live is about to start, or someone went live.
      await pushFull(context, AdminScope(data: data, child: const LiveControlScreen()));
      return;
    }
    if (kind == 'donation') {
      await pushFull(context, AdminScope(data: data, child: const DonationsScreen()));
      return;
    }
    final collection = switch (kind) {
      'message' => 'contact_messages',
      'partner' => 'partners',
      'volunteer' => 'volunteers',
      'comment' => 'comments',
      _ => '',
    };
    final tab = inboxKinds.indexWhere((k) => k.collection == collection);
    if (tab < 0) return;
    openInbox(tab);
    if (collection == 'comments' || id.isEmpty) return;
    try {
      final doc = await data.doc('$collection/$id');
      if (doc == null || !mounted) return;
      await showInboxItem(context, inboxKinds[tab], {...doc, 'id': id});
    } catch (_) {}
  }

  void openInbox(int tab) {
    _keys[2].currentState?.popUntil((r) => r.isFirst);
    setState(() => index = 2);
    WidgetsBinding.instance.addPostFrameCallback((_) => _inbox.currentState?.show(tab));
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final tabs = [
      const NavTab('Home', Icons.home_outlined, Icons.home_rounded),
      const NavTab('Content', Icons.layers_outlined, Icons.layers_rounded),
      NavTab('Inbox', Icons.inbox_outlined, Icons.inbox_rounded, badge: data.inboxBadge > 0),
      const NavTab('More', Icons.grid_view_outlined, Icons.grid_view_rounded),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final nav = _keys[index].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (index != 0) {
          setState(() => index = 0);
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: Brand.sand,
        body: Stack(
          children: [
            IndexedStack(
              index: index,
              children: [
                for (var i = 0; i < 4; i++)
                  Navigator(
                    key: _keys[i],
                    onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _roots[i]),
                  ),
              ],
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: NavBar(index: index, onSelect: select, tabs: tabs),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
