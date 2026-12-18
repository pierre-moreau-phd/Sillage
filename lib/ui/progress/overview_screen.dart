import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../activities/activity_detail_screen.dart';
import '../activities/detail_sections.dart';
import '../activities/insight_sections.dart' show SectionNote;
import '../format.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../tokens.dart';
import '../widgets/day_watch.dart';
import '../widgets/reload_on_changes.dart';
import 'sport_filter.dart';

/// Bilan : totaux par semaine (moyenne des quatre dernières), de l'année et depuis le début,
/// semaines d'affilée, plus grandes sorties.
class OverviewScreen extends StatefulWidget {
  /// Crée l'écran ; [mapTiles] faux et [clock] fixe dans les tests.
  const OverviewScreen({super.key, this.sport, this.mapTiles = true, this.clock = DateTime.now});

  /// Sport montré d'abord ; null : le plus pratiqué.
  final Sport? sport;

  /// Charger les tuiles de la sortie ouverte d'ici.
  final bool mapTiles;

  /// Heure courante.
  final Clock clock;

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> with ReloadOnChanges {
  List<ActivitySummary>? _all;
  Sport? _sport;

  @override
  List<Stream<void>> changesOf(AppServices services) => [services.activities.changes];

  @override
  Future<void> reload() async {
    final all = await SillageScope.of(context).activities.list();
    if (!mounted) return;
    setState(() {
      // Ouvert sur le sport le plus pratiqué : « Tous » additionne course et remontées mécaniques.
      if (_all == null) _sport = widget.sport ?? mostFrequentSport(all.map((a) => a.sport));
      _all = all;
      if (_sport != null && !all.any((a) => a.sport == _sport)) _sport = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final all = _all;
    return Scaffold(
      appBar: AppBar(title: Text(t.overviewTitle)),
      body: all == null ? const SizedBox.shrink() : _content(t, all),
    );
  }

  Widget _content(AppText t, List<ActivitySummary> all) {
    final sport = _sport;
    final now = widget.clock();
    final o = overviewOf(sport == null ? all : all.where((a) => a.sport == sport), now: now);
    return ListView(
      padding: const EdgeInsets.only(bottom: SillageSizes.gapLarge),
      children: [
        SportFilter(
          sports: presentSports(all.map((a) => a.sport)),
          selected: sport,
          onChanged: (s) => setState(() => _sport = s),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SillageSizes.page,
            SillageSizes.gap * 2,
            SillageSizes.page,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TotalsTable(overview: o, year: now.toLocal().year),
              SectionNote(t.overviewRecentNote),
              const SizedBox(height: SillageSizes.gap * 2),
              const Divider(),
              DetailLine(label: t.overviewStreak, value: '${o.weekStreak}'),
              const Divider(),
              if (o.farthest != null) SectionTitle(t.overviewBiggest),
              ...divided([
                if (o.farthest case final a?)
                  _biggest(t.overviewFarthest, a, '${formatKm(a.distance)} ${t.unitKm}'),
                if (o.longest case final a?)
                  _biggest(t.overviewLongest, a, formatSeconds(a.moving)),
                if (o.highest case final a?)
                  _biggest(
                    t.overviewHighest,
                    a,
                    '${formatMeters(a.elevationGain)} ${t.unitMeters}',
                  ),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _biggest(String label, ActivitySummary a, String value) => DetailLine(
    label: label,
    value: value,
    note: AppText.of(context).recordsOrigin(a.start.toLocal(), a.name),
    onTap: () => unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ActivityDetailScreen(activityId: a.id, mapTiles: widget.mapTiles),
        ),
      ),
    ),
  );
}

/// Distance, durée, D+ et nombre de sorties : par semaine, cette année, en tout.
class _TotalsTable extends StatelessWidget {
  const _TotalsTable({required this.overview, required this.year});

  final Overview overview;
  final int year;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final head = text.labelMedium?.copyWith(color: colors.muted);
    final cell = figureStyle.copyWith(fontSize: text.titleMedium?.fontSize, color: colors.ink);
    final o = overview;
    TableRow row(String label, String Function(PeriodTotal p, int weeks) value) => TableRow(
      children: [
        Text(label, style: head),
        for (final (p, weeks) in [(o.recent, recentWeeks), (o.year, 1), (o.all, 1)])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: SillageSizes.gap),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(value(p, weeks), style: cell),
            ),
          ),
      ],
    );
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox.shrink(),
            for (final title in [t.overviewRecent, '$year', t.overviewAll])
              Text(title, style: head, textAlign: TextAlign.end),
          ],
        ),
        row(
          '${t.figureDistance}, ${t.unitKm}',
          (p, weeks) => formatDecimal(p.distance / weeks / 1000),
        ),
        row(t.figureDuration, (p, weeks) => formatSeconds(p.moving / weeks)),
        row(
          '${t.figureClimb}, ${t.unitMeters}',
          (p, weeks) => formatMeters(p.elevationGain == null ? null : p.elevationGain! / weeks),
        ),
        row(
          t.overviewCount,
          (p, weeks) => weeks == 1 ? '${p.count}' : formatDecimal(p.count / weeks),
        ),
      ],
    );
  }
}
