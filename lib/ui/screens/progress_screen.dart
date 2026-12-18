import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../heat/heat_screen.dart';
import '../l10n/app_text.dart';
import '../progress/overview_screen.dart';
import '../progress/records_screen.dart';
import '../progress/sport_filter.dart';
import '../progress/trends_screen.dart';
import '../progress/volume_chart.dart';
import '../segments/segments_screen.dart';
import '../services.dart';
import '../settings/import_screen.dart';
import '../tokens.dart';
import '../widgets/day_watch.dart';
import '../widgets/empty_state.dart';
import '../widgets/reload_on_changes.dart';
import 'settings_screen.dart';

/// Nombre de semaines, ou de mois, du graphique de volume.
const progressPeriods = 12;

/// Onglet Progrès : volume par semaine ou par mois (12 périodes, filtrable par sport), puis les
/// entrées Bilan, Tendances, Records, Segments et Carte de chaleur. Réglages par l'icône en haut.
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
      appBar: AppBar(
        title: Text(t.tabProgress),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: t.settingsTitle,
            onPressed: () => _open(const SettingsScreen()),
          ),
        ],
      ),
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
      padding: const EdgeInsets.symmetric(vertical: SillageSizes.gap),
      children: [
        SportFilter(
          sports: presentSports(all.map((a) => a.sport)),
          selected: sport,
          onChanged: (s) => setState(() => _sport = s),
        ),
        Padding(
          padding: const EdgeInsets.all(SillageSizes.page),
          child: PeriodVolume(
            periods: periods,
            months: _months,
            selected: selected,
            metric: _metric,
            onSelect: (i) => setState(() => _selected = i),
            onMetric: (m) => setState(() => _metric = m),
          ),
        ),
        Center(
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(t.progressWeeks)),
              ButtonSegment(value: true, label: Text(t.progressMonths)),
            ],
            selected: {_months},
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            onSelectionChanged: (s) => setState(() {
              _months = s.single;
              _selected = null;
            }),
          ),
        ),
        const SizedBox(height: SillageSizes.page),
        const Divider(),
        _Entry(
          icon: Icons.functions,
          title: t.overviewTitle,
          onTap: () => _open(OverviewScreen(mapTiles: widget.mapTiles, clock: widget.clock)),
        ),
        _Entry(
          icon: Icons.show_chart,
          title: t.trendsTitle,
          onTap: () => _open(TrendsScreen(clock: widget.clock)),
        ),
        _Entry(
          icon: Icons.emoji_events_outlined,
          title: t.recordsTitle,
          onTap: () => _open(const RecordsScreen()),
        ),
        _Entry(
          icon: Icons.flag_outlined,
          title: t.segmentsTitle,
          onTap: () => _open(SegmentsScreen(mapTiles: widget.mapTiles)),
        ),
        _Entry(
          icon: Icons.blur_on,
          title: t.heatTitle,
          onTap: () => _open(HeatScreen(mapTiles: widget.mapTiles)),
        ),
      ],
    );
  }
}

/// Une entrée vers un écran du Progrès.
class _Entry extends StatelessWidget {
  const _Entry({required this.icon, required this.title, required this.onTap});

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
      leading: Icon(icon, color: colors.primary),
      title: Text(title),
      trailing: Icon(Icons.chevron_right, color: colors.muted),
      onTap: onTap,
    );
  }
}
