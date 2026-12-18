import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/trend_queries.dart';
import '../../domain/domain.dart';
import '../activities/activity_text.dart';
import '../activities/profile_chart.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/day_watch.dart';
import '../widgets/empty_state.dart';
import '../widgets/reload_on_changes.dart';
import 'bars_painter.dart';
import 'sport_filter.dart';

/// Tendances d'un sport, un point par sortie : allure, cardio, mètres par battement, cadence,
/// VO2 max ; puis charge par semaine. Une courbe n'apparaît qu'avec deux sorties qui ont la
/// mesure.
class TrendsScreen extends StatefulWidget {
  /// Crée l'écran ; [clock] fixe dans les tests.
  const TrendsScreen({super.key, this.sport, this.clock = DateTime.now});

  /// Sport montré d'abord ; null : le plus pratiqué.
  final Sport? sport;

  /// Heure courante (semaines de la charge).
  final Clock clock;

  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> with ReloadOnChanges {
  List<TrendPoint>? _all;
  late Sport? _sport = widget.sport;

  @override
  List<Stream<void>> changesOf(AppServices services) => [services.activities.changes];

  @override
  Future<void> reload() async {
    final all = await SillageScope.of(context).activities.trends();
    if (!mounted) return;
    setState(() {
      _all = all;
      if (!all.any((p) => p.sport == _sport)) _sport = mostFrequentSport(all.map((p) => p.sport));
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final all = _all, sport = _sport;
    final points = [...?all?.where((p) => p.sport == sport)];
    return Scaffold(
      appBar: AppBar(title: Text(t.trendsTitle)),
      body: all == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.only(bottom: SillageSizes.gapLarge),
              children: [
                SportFilter(
                  sports: presentSports(all.map((p) => p.sport)),
                  selected: sport,
                  showAll: false,
                  onChanged: (s) => setState(() => _sport = s),
                ),
                if (sport == null || points.length < 2)
                  EmptyState(
                    icon: Icons.show_chart,
                    title: t.trendsEmptyTitle,
                    body: t.trendsEmptyBody,
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
                    child: Column(children: _charts(t, sport, points)),
                  ),
              ],
            ),
    );
  }

  List<Widget> _charts(AppText t, Sport sport, List<TrendPoint> points) {
    final speed = showsSpeed(sport);
    final loads = weeklyLoads(points, now: widget.clock());
    return [
      _TrendChart(
        title: speed ? t.trendsSpeed : t.trendsPace,
        points: points,
        of: (p) => p.avgSpeed <= 0 ? null : (speed ? p.avgSpeed : 1000 / p.avgSpeed),
        format: speed ? formatKmh : formatPace,
        unit: speedOrPaceUnit(t, sport),
        invertY: !speed,
        minSpan: speed ? 1 : 30,
      ),
      _TrendChart(
        title: t.trendsHr,
        points: points,
        of: (p) => p.avgHr?.toDouble(),
        format: formatMeters,
        unit: t.activityHrUnit,
        minSpan: 10,
      ),
      _TrendChart(
        title: t.trendsBeat,
        note: t.trendsBeatNote,
        points: points,
        of: (p) => p.metersPerBeat,
        format: (v) => formatDecimal(v, digits: 2),
        unit: t.unitMeters,
        minSpan: 0.1,
      ),
      _TrendChart(
        title: t.trendsCadence,
        points: points,
        of: (p) => p.avgCadence?.toDouble(),
        format: formatMeters,
        unit: cadenceUnit(t, sport),
        minSpan: 10,
      ),
      _TrendChart(
        title: t.trendsVo2max,
        points: points,
        of: (p) => p.vo2max,
        format: formatMeters,
        unit: t.watchVo2maxUnit,
        minSpan: 4,
      ),
      if (loads.any((l) => l.$2 > 0)) _LoadBars(loads: loads),
    ];
  }
}

/// Titre et dernière valeur, au-dessus d'un graphique.
class _Head extends StatelessWidget {
  const _Head({required this.title, required this.value, this.note});

  final String title;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: SillageSizes.gapLarge, bottom: SillageSizes.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: text.titleSmall?.copyWith(color: colors.ink)),
              ),
              Text(
                value,
                style: figureStyle.copyWith(
                  fontSize: text.titleMedium?.fontSize,
                  color: colors.ink,
                ),
              ),
            ],
          ),
          if (note != null) Text(note!, style: text.bodySmall?.copyWith(color: colors.muted)),
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.title,
    required this.points,
    required this.of,
    required this.format,
    required this.unit,
    required this.minSpan,
    this.note,
    this.invertY = false,
  });

  final String title;
  final String? note;
  final List<TrendPoint> points;

  /// Mesure d'une sortie ; null si elle ne l'a pas (la courbe la saute).
  final double? Function(TrendPoint) of;
  final String Function(double) format;
  final String unit;
  final double minSpan;
  final bool invertY;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final known = [
      for (final p in points)
        if (of(p) case final v?) (p.start, v),
    ];
    if (known.length < 2) return const SizedBox.shrink();
    final first = known.first.$1, last = known.last.$1;
    // Sur deux années, « 27 oct. » ne dit pas laquelle.
    final years = first.toLocal().year != last.toLocal().year;
    String edge(DateTime d) =>
        years ? DateFormat.yMMMd('fr').format(d.toLocal()) : t.progressDateShort(d.toLocal());
    return Column(
      children: [
        _Head(title: title, note: note, value: '${format(known.last.$2)} $unit'),
        ProfileChart(
          points: [for (final (d, v) in known) (d.difference(first).inMinutes.toDouble(), v)],
          formatY: format,
          unit: unit,
          xUnit: '',
          invertY: invertY,
          minSpan: minSpan,
          dots: true,
          startLabel: edge(first),
          endLabel: edge(last),
        ),
      ],
    );
  }
}

class _LoadBars extends StatelessWidget {
  const _LoadBars({required this.loads});

  final List<(DateTime, double)> loads;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final small = Theme.of(context).textTheme.labelSmall;
    return Column(
      children: [
        _Head(title: t.trendsLoad, value: formatMeters(loads.last.$2)),
        CustomPaint(
          size: const Size(double.infinity, SillageSizes.chart),
          painter: BarsPainter(
            values: [for (final (_, load) in loads) load],
            selected: loads.length - 1,
            color: colors.primary,
            emptyColor: colors.line,
          ),
        ),
        const SizedBox(height: SillageSizes.gap),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(t.progressDateShort(loads.first.$1), style: small),
            Text(t.progressDateShort(loads.last.$1), style: small),
          ],
        ),
      ],
    );
  }
}
