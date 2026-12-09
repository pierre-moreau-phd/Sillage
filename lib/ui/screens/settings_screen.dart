import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../widgets/empty_state.dart';

/// Réglages, ouverts depuis Progrès (provisoire : écran vide jusqu'au lot S3b).
class SettingsScreen extends StatelessWidget {
  /// Crée l'écran.
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.settingsTitle)),
      body: EmptyState(icon: Icons.tune, title: t.settingsTitle, body: t.settingsEmptyBody),
    );
  }
}
