import 'package:flutter/material.dart';

import 'l10n/app_text.dart';
import 'services.dart';
import 'shell.dart';
import 'tokens.dart';

/// Application Sillage : thèmes clair et sombre (selon le système), français seul.
class SillageApp extends StatelessWidget {
  /// Crée l'application sur [services] ; [mapTiles] faux dans les tests (pas de réseau).
  const SillageApp({super.key, required this.services, this.mapTiles = true});

  /// Données et enregistrement.
  final AppServices services;

  /// Charger les tuiles de carte.
  final bool mapTiles;

  @override
  Widget build(BuildContext context) {
    return SillageScope(
      services: services,
      child: MaterialApp(
        onGenerateTitle: (context) => AppText.of(context).appTitle,
        theme: sillageTheme(Brightness.light),
        darkTheme: sillageTheme(Brightness.dark),
        locale: const Locale('fr'),
        supportedLocales: AppText.supportedLocales,
        localizationsDelegates: AppText.localizationsDelegates,
        debugShowCheckedModeBanner: false,
        home: Shell(mapTiles: mapTiles),
      ),
    );
  }
}
