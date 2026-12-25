import 'package:material_ui/material_ui.dart';

import '../data/content.dart';
import '../services/downloads.dart';
import '../services/player.dart';

/// Gives every screen access to the app services.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.content, required this.downloads, required this.player, required super.child});

  final ContentStore content;
  final Downloads downloads;
  final Player player;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}
