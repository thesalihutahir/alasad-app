import 'package:material_ui/material_ui.dart';

import '../data.dart';

class AdminScope extends InheritedNotifier<AdminData> {
  const AdminScope({super.key, required AdminData data, required super.child}) : super(notifier: data);

  static AdminData of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AdminScope>()!.notifier!;
  static AdminData read(BuildContext context) => context.getInheritedWidgetOfExactType<AdminScope>()!.notifier!;
}
