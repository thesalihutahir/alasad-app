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

/// "6 videos" in the chosen language. Arabic uses "الفيديوهات: 6", which
/// reads correctly for any number without plural forms.
String trN(int n, String unit) {
  final l = Lang.current.value;
  if (l == AppLang.en) return '$n $unit';
  final u = _units[unit];
  if (u == null) return '$n $unit';
  return l == AppLang.ha ? '${u.$1} $n' : '${u.$2}: $n';
}

const _units = <String, (String, String)>{
  'videos': ('Bidiyo', 'الفيديوهات'),
  'parts': ('Kashi', 'الأجزاء'),
  'books': ('Littattafai', 'الكتب'),
  'episodes': ('Kashi', 'الحلقات'),
  'tracks': ('Sautuka', 'المقاطع'),
  'photos': ('Hotuna', 'الصور'),
  'files': ('Fayiloli', 'الملفات'),
  'programs': ('Shirye-shirye', 'البرامج'),
  'program': ('Shiri', 'البرامج'),
};

/// "12 min ago" and similar short times.
String trAgo(int n, String unit) => switch (Lang.current.value) {
      AppLang.en => '$n $unit ago',
      AppLang.ha => switch (unit) { 'min' => 'Minti $n da suka wuce', 'h' => 'Awa $n da suka wuce', _ => 'Kwana $n da suka wuce' },
      AppLang.ar => switch (unit) { 'min' => 'منذ $n د', 'h' => 'منذ $n س', _ => 'منذ $n يوم' },
    };

/// "3 of 6" (track position).
String trOf(int a, int b) => switch (Lang.current.value) {
      AppLang.en => '$a of $b',
      AppLang.ha => '$a cikin $b',
      AppLang.ar => '$a من $b',
    };

/// "$n min" (minutes).
String trMin(int n) => switch (Lang.current.value) {
      AppLang.en => '$n min',
      AppLang.ha => 'Minti $n',
      AppLang.ar => '$n دقيقة',
    };
