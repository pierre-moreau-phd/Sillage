import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../progress/progress_menu.dart';
import '../progress/sport_filter.dart';
import '../progress/volume_chart.dart';
import '../services.dart';
import '../settings/import_screen.dart';
import '../tokens.dart';
import '../widgets/day_watch.dart';
import '../widgets/empty_state.dart';
import '../widgets/reload_on_changes.dart';
import '../widgets/settings_button.dart';

/// Nombre de semaines, ou de mois, du graphique de volume.
const progressPeriods = 12;

/// Onglet Progrès : volume par semaine ou par mois (12 périodes, filtrable par sport), puis le
/// menu ([ProgressMenu]). Réglages par l'icône en haut.
class ProgressScreen extends StatefulWidget {
  /// Crée l'écran ; [mapTiles] faux dans les tests (cartes sans tuiles).
  const ProgressScreen({super.key, this.mapTiles = true, this.clock = DateTime.now});

  /// Charger les tuiles des cartes ouvertes d'ici.
  final bool mapTiles;

  /// Heure courante (semaine en cours ; remplaçable dans les tests).
  final Clock clock;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> with ReloadOnChanges, DayWatch {
  List<ActivitySummary>? _all;
  Sport? _sport;
  int? _selected;
  bool _months = false;
  VolumeMetric _metric = VolumeMetric.distance;

  @override
  List<Stream<void>> changesOf(AppServices services) => [services.activities.changes];

  @override
  DateTime now() => widget.clock();

  @override
  void onDayChanged() => setState(() {}); // les semaines sont recalculées à la construction

  @override
  Future<void> reload() async {
    final all = await SillageScope.of(context).activities.list();
    if (!mounted) return;
    setState(() {
      _all = all;
      if (_sport != null && !all.any((a) => a.sport == _sport)) _sport = null;
    });
  }

  void _open(Widget screen) =>
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)));

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final all = _all;
    return Scaffold(
      appBar: TabAppBar(title: t.tabProgress),
      body: switch (all) {
        null => const SizedBox.shrink(),
        [] => _empty(t),
        _ => _content(t, all),
      },
    );
  }

  Widget _empty(AppText t) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        EmptyState(
          icon: Icons.insights_outlined,
          title: t.progressEmptyTitle,
          body: t.progressEmptyBody,
        ),
        TextButton.icon(
          onPressed: () => _open(const ImportScreen()),
          icon: const Icon(Icons.file_download_outlined),
          label: Text(t.progressImport),
        ),
      ],
    ),
  );

  Widget _content(AppText t, List<ActivitySummary> all) {
    final sport = _sport;
    final shown = sport == null ? all : all.where((a) => a.sport == sport);
    final periods = _months
        ? monthlyTotals(shown, months: progressPeriods, now: now())
        : weeklyTotals(shown, weeks: progressPeriods, now: now());
    final selected = (_selected ?? periods.length - 1).clamp(0, periods.length - 1);
    return ListView(
      padding: const EdgeInsets.only(bottom: SillageSizes.page),
      children: [
        SportFilter(
          sports: presentSports(all.map((a) => a.sport)),
          selected: sport,
          onChanged: (s) => setState(() => _sport = s),
        ),
        const SizedBox(height: SillageSizes.gap),
        PeriodVolume(
          periods: periods,
          months: _months,
          selected: selected,
          metric: _metric,
          onSelect: (i) => setState(() => _selected = i),
          onMetric: (m) => setState(() => _metric = m),
          onMonths: (months) => setState(() {
            _months = months;
            _selected = null;
          }),
        ),
        const SizedBox(height: SillageSizes.gap),
        ProgressMenu(all: all, sport: sport, mapTiles: widget.mapTiles, clock: widget.clock),
      ],
    );
  }
}
