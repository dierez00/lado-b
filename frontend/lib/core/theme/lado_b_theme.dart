import 'package:material_ui/material_ui.dart';

abstract final class LadoBColors {
  static const background = Color(0xFF140E1D);
  static const surface = Color(0xFF241B33);
  static const text = Color(0xFFF7EFF8);
  static const muted = Color(0xFFC8BCD5);
  static const accent = Color(0xFFEF83AD);
  static const station = Color(0xFFAD8AD0);
}

ThemeData ladoBTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: LadoBColors.accent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: LadoBColors.accent,
        onPrimary: LadoBColors.background,
        secondary: LadoBColors.station,
        surface: LadoBColors.surface,
        onSurface: LadoBColors.text,
        onSurfaceVariant: LadoBColors.muted,
      );

  final theme = ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: LadoBColors.background,
    fontFamily: 'Source Sans 3',
  );

  return theme.copyWith(
    textTheme: theme.textTheme.copyWith(
      displayLarge: theme.textTheme.displayLarge?.copyWith(
        fontFamily: 'Barlow Condensed',
        fontWeight: FontWeight.w600,
        height: 0.94,
        fontSize: 62,
      ),
      headlineMedium: theme.textTheme.headlineMedium?.copyWith(
        fontFamily: 'Barlow Condensed',
        fontWeight: FontWeight.w600,
      ),
    ),
    appBarTheme: const AppBarThemeData(
      backgroundColor: LadoBColors.background,
      foregroundColor: LadoBColors.text,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: LadoBColors.surface,
      indicatorColor: LadoBColors.background,
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: LadoBColors.surface,
      indicatorColor: LadoBColors.background,
    ),
  );
}
