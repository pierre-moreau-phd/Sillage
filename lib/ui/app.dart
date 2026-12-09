import 'package:flutter/material.dart';

import 'l10n/app_text.dart';
import 'shell.dart';
import 'tokens.dart';

/// Application Sillage : thèmes clair et sombre (selon le système), français seul.
class SillageApp extends StatelessWidget {
  /// Crée l'application.
  const SillageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppText.of(context).appTitle,
      theme: sillageTheme(Brightness.light),
      darkTheme: sillageTheme(Brightness.dark),
      locale: const Locale('fr'),
      supportedLocales: AppText.supportedLocales,
      localizationsDelegates: AppText.localizationsDelegates,
      debugShowCheckedModeBanner: false,
      home: const Shell(),
    );
  }
}
