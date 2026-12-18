/// Thèmes clair et sombre, construits sur les tokens (aucune couleur ici).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Thème clair ou sombre de Sillage ; [palette] remplace sa palette (panneau sombre de
/// l'enregistrement).
ThemeData sillageTheme(Brightness brightness, {SillageColors? palette}) {
  final c = palette ?? (brightness == Brightness.dark ? SillageColors.dark : SillageColors.light);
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
      titleTextStyle: displayStyle(SillageSizes.blockTitle, c.ink),
    ),
    textTheme: _textTheme,
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.primarySoft,
      surfaceTintColor: c.surface,
      elevation: 0,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: c.primarySoft,
      disabledColor: c.surface,
      shape: const StadiumBorder(),
      side: WidgetStateBorderSide.resolveWith(
        (states) =>
            BorderSide(color: states.contains(WidgetState.selected) ? c.primarySoft : c.line),
      ),
      iconTheme: IconThemeData(color: c.primary, size: SillageSizes.chipIcon),
      padding: const EdgeInsets.symmetric(
        horizontal: SillageSizes.gap,
        vertical: SillageSizes.gap * 1.25,
      ),
    ),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
  );
}

/// Sans l'espacement des lettres que Material ajoute aux petits textes : Space Grotesk est déjà
/// large.
const TextTheme _textTheme = TextTheme(
  titleMedium: _plain,
  titleSmall: _plain,
  bodyLarge: _plain,
  bodyMedium: _plain,
  bodySmall: _plain,
  labelLarge: _plain,
  labelMedium: _plain,
  labelSmall: _plain,
);
const TextStyle _plain = TextStyle(letterSpacing: 0);

/// Barre système au-dessus d'une carte : icônes sombres, le fond de carte est clair dans les
/// deux thèmes.
const SystemUiOverlayStyle overMapStyle = SystemUiOverlayStyle(
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
);
