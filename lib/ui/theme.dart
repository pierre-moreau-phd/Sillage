/// Thèmes clair et sombre, construits sur les tokens (aucune couleur ici).
library;

import 'package:flutter/material.dart';

import 'tokens.dart';

/// Thème clair ou sombre de Sillage.
ThemeData sillageTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? SillageColors.dark : SillageColors.light;
  final scheme = ColorScheme.fromSeed(seedColor: c.primary, brightness: brightness).copyWith(
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondaryContainer: c.primarySoft,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    outline: c.line,
    outlineVariant: c.line,
    error: c.alert,
  );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: sillageFont,
    scaffoldBackgroundColor: c.background,
    extensions: [c],
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.primarySoft,
      surfaceTintColor: c.surface,
      elevation: 0,
    ),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
  );
}
