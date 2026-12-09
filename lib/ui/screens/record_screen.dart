import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../widgets/empty_state.dart';

/// Onglet Enregistrer (provisoire : écran vide jusqu'au lot S2).
class RecordScreen extends StatelessWidget {
  /// Crée l'écran.
  const RecordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.tabRecord)),
      body: EmptyState(
        icon: Icons.radio_button_checked,
        title: t.recordEmptyTitle,
        body: t.recordEmptyBody,
      ),
    );
  }
}
