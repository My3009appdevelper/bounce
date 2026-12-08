import 'package:flutter/material.dart';

ThemeData bounceTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff218674),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xff86e2cd) : const Color(0xff006857),
        onPrimary: dark ? const Color(0xff00382e) : Colors.white,
        surface: dark ? const Color(0xff0e1320) : const Color(0xfff6f9f7),
        onSurface: dark ? const Color(0xffeef4f5) : const Color(0xff162c2c),
        surfaceContainerLow: dark ? const Color(0xff151c2a) : Colors.white,
        surfaceContainerHigh: dark
            ? const Color(0xff202b3e)
            : const Color(0xffe7efed),
        outline: dark ? const Color(0xff8396a7) : const Color(0xff59716e),
        outlineVariant: dark
            ? const Color(0xff3a495b)
            : const Color(0xffc8d7d2),
        tertiary: dark ? const Color(0xffffcc70) : const Color(0xff805100),
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    fontFamily: 'Roboto',
  );
  final type = base.textTheme
      .copyWith(
        headlineSmall: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        titleSmall: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        bodyMedium: const TextStyle(fontSize: 14),
        bodySmall: const TextStyle(fontSize: 12),
        labelSmall: const TextStyle(
          fontSize: 11,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      )
      .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface);

  return base.copyWith(
    textTheme: type,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      titleTextStyle: type.titleLarge,
      scrolledUnderElevation: 0,
    ),
    drawerTheme: DrawerThemeData(backgroundColor: colors.surfaceContainerLow),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainerLow,
      titleTextStyle: type.titleLarge,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: colors.primary,
      unselectedLabelColor: colors.onSurfaceVariant,
      indicatorColor: colors.primary,
      dividerColor: colors.outlineVariant,
      labelStyle: type.titleSmall,
      unselectedLabelStyle: type.titleSmall,
    ),
  );
}
