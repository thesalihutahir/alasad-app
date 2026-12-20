import 'package:material_ui/material_ui.dart';

class Brand {
  static const gold = Color(0xFFD17600);
  static const brownDark = Color(0xFF432E16);
  static const brown = Color(0xFF655037);
  static const sand = Color(0xFFF8F6F2);
  static const beige = Color(0xFFF0E4D4);
  static const gray = Color(0xFF6B7280);
  static const lightGray = Color(0xFF9CA3AF);
  static const border = Color(0xFFF3F4F6);
  static const line = Color(0xFFE9E3DA);
  static const muted = Color(0xFF8A7A66);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.gold,
    primary: Brand.brownDark,
    secondary: Brand.gold,
    surface: Colors.white,
    brightness: Brightness.light,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Lato');
  final t = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: Colors.white,
    textTheme: t.copyWith(
      headlineMedium: t.headlineMedium?.copyWith(fontFamily: 'Agency', color: Brand.brownDark, fontSize: 30, height: 1.05),
      headlineSmall: t.headlineSmall?.copyWith(fontFamily: 'Agency', color: Brand.brownDark, fontSize: 24, height: 1.1),
      titleLarge: t.titleLarge?.copyWith(fontFamily: 'Agency', color: Brand.brownDark, fontSize: 22),
      titleMedium: t.titleMedium?.copyWith(color: Brand.brownDark, fontWeight: FontWeight.w700, fontSize: 15),
      bodyMedium: t.bodyMedium?.copyWith(color: Brand.brown, fontSize: 14),
      bodySmall: t.bodySmall?.copyWith(color: Brand.muted, fontSize: 12),
      labelSmall: t.labelSmall?.copyWith(color: Brand.muted, fontSize: 11, letterSpacing: 0.2),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: Brand.brownDark,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Brand.gold.withValues(alpha: 0.14),
      surfaceTintColor: Colors.transparent,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
          color: s.contains(WidgetState.selected) ? Brand.brownDark : Brand.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Brand.gold : Brand.muted),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: Brand.brownDark,
      side: const BorderSide(color: Brand.line),
      labelStyle: const TextStyle(fontFamily: 'Lato', color: Brand.brownDark, fontSize: 13),
      secondaryLabelStyle: const TextStyle(fontFamily: 'Lato', color: Colors.white, fontSize: 13),
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: Brand.gold,
      inactiveTrackColor: Brand.line,
      thumbColor: Brand.gold,
      trackHeight: 3,
    ),
    dividerTheme: const DividerThemeData(color: Brand.line, thickness: 1, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Brand.brownDark),
  );
}
