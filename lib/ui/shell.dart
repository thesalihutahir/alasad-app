import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';

import '../services/push.dart';
import 'router.dart';
import 'screens/downloads_screen.dart';
import 'screens/home_screen.dart';
import 'screens/media_screen.dart';
import 'screens/more_screen.dart';
import 'theme.dart';
import 'widgets/mini_player.dart';
import '../update/update_check.dart';

/// Space the floating nav bar (and mini player) take at the bottom of a page.
const double navInset = 176;

class NavTab {
  const NavTab(this.label, this.icon, this.activeIcon, {this.badge = false});
  final String label;
  final IconData icon;
  final IconData activeIcon;

  /// Shows a small gold dot (for example unread messages).
  final bool badge;
}

const _tabs = [
  NavTab('Home', Icons.home_outlined, Icons.home_rounded),
  NavTab('Media', Icons.smart_display_outlined, Icons.smart_display_rounded),
  NavTab('Downloads', Icons.download_outlined, Icons.download_rounded),
  NavTab('More', Icons.grid_view_outlined, Icons.grid_view_rounded),
];

/// The app frame: four tabs, each with its own page stack, a floating nav bar
/// and the mini player above it.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  static AppShellState? maybeOf(BuildContext context) => context.findAncestorStateOfType<AppShellState>();

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int index = 0;
  final _keys = List.generate(_tabs.length, (_) => GlobalKey<NavigatorState>());
  final _roots = const <Widget>[HomeScreen(), MediaScreen(), DownloadsScreen(), MoreScreen()];

  @override
  void initState() {
    super.initState();
    // Tapping a push opens its page from whichever tab is showing.
    Push.instance.attach((path) {
      final ctx = _keys[index].currentContext;
      if (ctx != null) go(ctx, path);
    });
    // Check for a newer version on every launch, once Home has settled.
    WidgetsBinding.instance.addObserver(this);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) checkForUpdate(context, app: 'public', force: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) checkForUpdate(context, app: 'public');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void select(int i, {bool toRoot = false}) {
    if (i == index || toRoot) _keys[i].currentState?.popUntil((r) => r.isFirst);
    setState(() => index = i);
  }

  @override
  Widget build(BuildContext context) {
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
                for (var i = 0; i < _tabs.length; i++)
                  Navigator(
                    key: _keys[i],
                    onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _roots[i]),
                  ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const MiniPlayer(),
                      NavBar(index: index, onSelect: (i) => select(i)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class NavBar extends StatelessWidget {
  const NavBar({super.key, required this.index, required this.onSelect, this.tabs = _tabs});
  final int index;
  final ValueChanged<int> onSelect;
  final List<NavTab> tabs;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Brand.brownDark,
        borderRadius: BorderRadius.circular(34),
        boxShadow: [BoxShadow(color: Brand.brownDark.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 12))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < tabs.length; i++)
            Semantics(
              button: true,
              selected: i == index,
              label: tabs[i].label,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(i);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  height: 48,
                  padding: EdgeInsets.symmetric(horizontal: i == index ? 18 : 14),
                  decoration: BoxDecoration(color: i == index ? Brand.beige : Colors.transparent, borderRadius: BorderRadius.circular(24)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(i == index ? tabs[i].activeIcon : tabs[i].icon, size: 22, color: i == index ? Brand.brownDark : Brand.sand.withValues(alpha: 0.6)),
                          if (tabs[i].badge && i != index)
                            Positioned(
                              right: -3,
                              top: -2,
                              child: Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: Brand.gold,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Brand.brownDark, width: 2),
                                ),
                              ),
                            ),
                        ],
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        child: i == index
                            ? Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: Text(
                                  tabs[i].label,
                                  style: const TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
