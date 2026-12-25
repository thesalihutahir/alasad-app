import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strings.dart';

/// The app's menu language. English unless the person picks another in More.
/// (The Admin app never sets one, so its screens stay English.)
enum AppLang {
  en('English', 'English'),
  ha('Hausa', 'Hausa'),
  ar('Arabic', 'العربية');

  const AppLang(this.english, this.native);
  final String english;
  final String native;
}

class Lang {
  static final current = ValueNotifier<AppLang>(AppLang.en);
  static const _key = 'app_lang';

  static bool get rtl => current.value == AppLang.ar;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final v = p.getString(_key);
    current.value = AppLang.values.firstWhere((l) => l.name == v, orElse: () => AppLang.en);
  }

  static Future<void> set(AppLang l) async {
    current.value = l;
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, l.name);
  }
}

/// The text in the chosen language, or the English text when there is no translation.
String tr(String english) {
  final l = Lang.current.value;
  if (l == AppLang.en) return english;
  final t = uiStrings[english];
  if (t != null) return l == AppLang.ha ? t.$1 : t.$2;
  // Labels shown in capitals (e.g. "EXPLORE") use the same words.
  final k = _lower[english.toLowerCase()];
  if (k == null) return english;
  final u = uiStrings[k]!;
  return l == AppLang.ha ? u.$1.toUpperCase() : u.$2;
}

final Map<String, String> _lower = {for (final k in uiStrings.keys) k.toLowerCase(): k};
