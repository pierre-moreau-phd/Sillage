import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../widgets/empty_state.dart';
import 'settings_screen.dart';

/// Onglet Progrès (provisoire : écran vide jusqu'au lot S3b), avec l'accès aux réglages.
class ProgressScreen extends StatelessWidget {
  /// Crée l'écran.
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.tabProgress),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: t.settingsTitle,
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: EmptyState(
        icon: Icons.insights_outlined,
        title: t.progressEmptyTitle,
        body: t.progressEmptyBody,
      ),
    );
  }
}
