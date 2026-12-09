import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../widgets/empty_state.dart';

/// Onglet Activités (provisoire : écran vide jusqu'au lot S3a).
class ActivitiesScreen extends StatelessWidget {
  /// Crée l'écran.
  const ActivitiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.tabActivities)),
      body: EmptyState(
        icon: Icons.route_outlined,
        title: t.activitiesEmptyTitle,
        body: t.activitiesEmptyBody,
      ),
    );
  }
}
