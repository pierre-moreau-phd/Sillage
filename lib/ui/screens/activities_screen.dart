import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../services.dart';
import '../widgets/empty_state.dart';

/// Onglet Activités (provisoire jusqu'au lot S3a : seulement le nombre d'activités).
class ActivitiesScreen extends StatefulWidget {
  /// Crée l'écran.
  const ActivitiesScreen({super.key});

  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> {
  StreamSubscription<void>? _changes;
  int _count = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_changes != null) return;
    final activities = SillageScope.of(context).activities;
    Future<void> load() async {
      final n = await activities.count();
      if (mounted) setState(() => _count = n);
    }

    _changes = activities.changes.listen((_) => unawaited(load()));
    unawaited(load());
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.tabActivities)),
      body: EmptyState(
        icon: Icons.route_outlined,
        title: _count == 0 ? t.activitiesEmptyTitle : t.activitiesCount(_count),
        body: _count == 0 ? t.activitiesEmptyBody : t.activitiesSoon,
      ),
    );
  }
}
