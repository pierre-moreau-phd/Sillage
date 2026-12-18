/// Haut des onglets : titre et accès aux Réglages, le même partout.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../screens/settings_screen.dart';
import '../tokens.dart';

/// Barre de titre d'un onglet.
class TabAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Crée la barre.
  const TabAppBar({super.key, required this.title});

  /// Nom de l'onglet.
  final String title;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + SillageSizes.gap);

  @override
  Widget build(BuildContext context) => AppBar(
    toolbarHeight: preferredSize.height,
    title: Text(title, style: displayStyle(SillageSizes.title, SillageColors.of(context).ink)),
    actions: const [SettingsButton()],
  );
}

/// Roue dentée : ouvre les Réglages.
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
