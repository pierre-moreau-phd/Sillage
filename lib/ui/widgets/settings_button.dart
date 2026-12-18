/// Accès aux Réglages, le même en haut de chaque onglet.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../screens/settings_screen.dart';

/// Roue dentée de la barre de titre : ouvre les Réglages.
class SettingsButton extends StatelessWidget {
  /// Crée le bouton.
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.settings_outlined),
    tooltip: AppText.of(context).settingsTitle,
    onPressed: () => unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
    ),
  );
}
