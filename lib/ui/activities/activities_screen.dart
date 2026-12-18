/// Onglet Activités : totaux de la semaine, puis les sorties de la plus récente à la plus
/// ancienne ; un toucher ouvre le détail ; tirer vers le bas synchronise Garmin.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../error_text.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../settings/garmin_text.dart';
import '../sport_text.dart';
import '../widgets/day_watch.dart';
import '../widgets/empty_state.dart';
import '../widgets/guarded.dart';
import '../widgets/settings_button.dart';
import 'activity_actions.dart';
import 'activity_detail_screen.dart';
import 'activity_tile.dart';

/// Liste des activités, relue à chaque changement (`ActivityRepository.changes`).
class ActivitiesScreen extends StatefulWidget {
  /// Crée l'onglet.
  const ActivitiesScreen({
    super.key,
    this.mapTiles = true,
    this.onOpenSegment,
    this.shareGpx = shareGpxFile,
    this.clock = DateTime.now,
  });

  /// Charger les tuiles de carte dans le détail (faux dans les tests).
  final bool mapTiles;

  /// Ouvre l'écran d'un segment (lot S3b, branché à la fusion) ; null : passages non touchables.
  final ValueChanged<String>? onOpenSegment;

  /// Partage d'un fichier GPX (remplaçable dans les tests).
  final GpxShare shareGpx;

  /// Heure courante (semaine en cours ; remplaçable dans les tests).
  final Clock clock;

  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> with DayWatch {
  StreamSubscription<void>? _changes;
  late AppServices _services;
  _ListState? _state;
  Object? _error;
  int _generation = 0;

  @override
  DateTime now() => widget.clock();

  /// Nouveau jour, ou retour au premier plan : totaux de la semaine recalculés (relecture S4
  /// 5.11), sans relire la base.
  @override
  void onDayChanged() {
    final state = _state;
    if (state != null) setState(() => _state = _ListState.of(state.items, now()));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _services = SillageScope.of(context);
    if (_changes != null) return;
    _changes = _services.activities.changes.listen((_) => unawaited(_load()));
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  /// Relit les résumés ; une lecture plus ancienne qui finit après une plus récente est ignorée.
  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final items = await _services.activities.list();
      if (!mounted || generation != _generation) return;
      setState(() {
        _state = _ListState.of(items, now());
        _error = null;
      });
    } on Object catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = e);
    }
  }

  /// Tirer pour actualiser : synchro Garmin, puis un message (ajoutées, rien de neuf, échec).
  Future<void> _refresh() {
    final t = AppText.of(context);
    return guarded(t, ScaffoldMessenger.maybeOf(context), () async {
      final result = await _services.garmin.sync(
        defaultName: (a) => proposedName(t, a.sport, a.start),
      );
      final text = garminResultText(t, result, asked: true);
      if (text != null && mounted) showGarminMessage(context, text);
    });
  }

  void _open(ActivitySummary s) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ActivityDetailScreen(
            activityId: s.id,
            mapTiles: widget.mapTiles,
            onOpenSegment: widget.onOpenSegment,
            shareGpx: widget.shareGpx,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final state = _state;
    final Widget body;
    if (state == null && _error != null) {
      body = _Scrollable(
        EmptyState(
          icon: Icons.error_outline,
          title: t.tabActivities,
          body: t.activitiesLoadError(errorText(t, _error!)),
        ),
      );
    } else if (state == null) {
      body = const SizedBox.shrink();
    } else if (state.items.isEmpty) {
      body = _Scrollable(
        EmptyState(
          icon: Icons.route_outlined,
          title: t.activitiesEmptyTitle,
          body: t.activitiesEmptyBody,
        ),
      );
    } else {
      // Construction paresseuse : seules les lignes visibles existent (critère 6).
      body = ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.items.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) return WeekHeader(total: state.week);
          final s = state.items[i - 1];
          return ActivityTile(key: ValueKey(s.id), summary: s, onTap: () => _open(s));
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(t.tabActivities), actions: const [SettingsButton()]),
      body: RefreshIndicator(onRefresh: _refresh, child: body),
    );
  }
}

/// Écran vide qu'on peut quand même tirer vers le bas (actualiser).
class _Scrollable extends StatelessWidget {
  const _Scrollable(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: child,
      ),
    ),
  );
}

/// Résumés et totaux de la semaine, calculés une fois par lecture (pas à chaque image).
class _ListState {
  const _ListState(this.items, this.week);

  factory _ListState.of(List<ActivitySummary> items, DateTime now) {
    return _ListState(items, weeklyTotals(items, weeks: 1, now: now).single);
  }

  final List<ActivitySummary> items;
  final PeriodTotal week;
}
