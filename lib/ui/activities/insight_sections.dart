/// Blocs d'analyse du détail : chiffres secondaires, zones, répartition, meilleurs temps,
/// comparaison, montre.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_detail_data.dart';
import 'activity_text.dart';
import 'charts_block.dart' show chartSmoothingSeconds;
import 'detail_sections.dart';

/// Cardio, cadence, puissance, calories et charge, trois par rangée ; seulement ce qui est connu.
class SecondaryFigures extends StatelessWidget {
  /// Crée les chiffres.
  const SecondaryFigures({super.key, required this.detail});

  /// Sortie affichée.
  final ActivityDetail detail;

  static const _perRow = 3;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final (s, i, w) = (detail.stats, detail.insights, detail.activity.watch);
    final items = [
      if (s.avgHr != null) (t.activityAvgHr, '${s.avgHr}', t.activityHrUnit),
      if (s.maxHr != null) (t.activityMaxHr, '${s.maxHr}', t.activityHrUnit),
      if (i.avgCadence != null)
        (t.figureCadence, '${i.avgCadence}', cadenceUnit(t, detail.activity.sport)),
      if (i.avgPower != null) (t.figurePower, '${i.avgPower}', t.unitWatts),
      if (w?.calories != null) (t.figureCalories, '${w!.calories}', t.unitKcal),
      if (w?.trainingLoad != null) (t.figureLoad, formatMeters(w!.trainingLoad), ''),
    ];
    return Column(
      children: [
        for (var from = 0; from < items.length; from += _perRow)
          Padding(
            padding: const EdgeInsets.only(top: SillageSizes.gap * 2),
            child: Row(
              children: [
                for (final (label, value, unit) in items.skip(from).take(_perRow))
                  Expanded(
                    child: Figure(
                      label: label,
                      value: value,
                      unit: unit,
                      size: SillageSizes.figureSmall,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Passages par tranche : libellé, barre, temps, part.
class BandBars extends StatelessWidget {
  /// Crée les barres ; [note] : unité ou origine des tranches.
  const BandBars({super.key, required this.bands, required this.note});

  /// Tranches : libellé, secondes, couleur de la barre.
  final List<(String label, double seconds, Color color)> bands;

  /// Précision sous les barres.
  final String note;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final cell = figureStyle.copyWith(fontSize: text.bodyMedium?.fontSize, color: colors.ink);
    final total = bands.fold(0.0, (s, b) => s + b.$2);
    final top = bands.fold(0.0, (m, b) => b.$2 > m ? b.$2 : m);
    Widget padded(Widget child, {double left = 0}) => Padding(
      padding: EdgeInsets.fromLTRB(left, SillageSizes.gap / 2, 0, SillageSizes.gap / 2),
      child: child,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
            2: IntrinsicColumnWidth(),
            3: IntrinsicColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            for (final (label, seconds, color) in bands)
              TableRow(
                children: [
                  padded(Text(label, style: cell)),
                  padded(
                    left: SillageSizes.gap * 1.5,
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: seconds > 0 ? (seconds / top).clamp(0.02, 1.0) : 0,
                        child: Container(
                          height: SillageSizes.splitBar,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(SillageSizes.splitBar / 2),
                          ),
                        ),
                      ),
                    ),
                  ),
                  padded(
                    left: SillageSizes.gap * 1.5,
                    Text(formatSeconds(seconds), style: cell, textAlign: TextAlign.end),
                  ),
                  padded(
                    left: SillageSizes.gap * 1.5,
                    Text(
                      '${formatMeters(total > 0 ? seconds / total * 100 : 0)} ${t.unitPercent}',
                      style: cell.copyWith(color: colors.muted),
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
          ],
        ),
        SectionNote(note),
      ],
    );
  }
}

/// Précision discrète en bas d'un bloc.
class SectionNote extends StatelessWidget {
  /// Crée la précision.
  const SectionNote(this.text, {super.key});

  /// Texte.
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SillageSizes.gap),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: SillageColors.of(context).muted),
      ),
    ),
  );
}

/// Meilleur temps de la sortie sur chaque distance, avec son rang parmi les sorties du sport.
List<Widget> bestEffortLines(AppText t, ActivityDetail d) => [
  for (final target in d.stats.bestEfforts.keys.toList()..sort())
    DetailLine(
      label: recordTargetLabel(t, target),
      value: formatSeconds(d.stats.bestEfforts[target]!),
      note: switch (d.ranks[target]) {
        (final rank, final count) => t.activitySegmentRank(rank, count),
        null => null,
      },
    ),
  SectionNote(t.recordsElapsed),
];

/// Allure (ou vitesse) et cardio, face aux sorties de distance proche.
List<Widget> comparisonLines(AppText t, ActivityDetail d, Comparison c) {
  final sport = d.activity.sport;
  return [
    DetailLine(
      label: speedOrPaceLabel(t, sport),
      value: measure(t, sport, d.stats.avgSpeed),
      note: t.activityCompareRank(c.rank, c.others + 1, measure(t, sport, c.meanSpeed)),
    ),
    if (d.stats.avgHr != null && c.meanHr != null)
      DetailLine(
        label: t.activityAvgHr,
        value: '${d.stats.avgHr} ${t.activityHrUnit}',
        note: t.activityCompareMean('${formatMeters(c.meanHr)} ${t.activityHrUnit}'),
      ),
    SectionNote(t.activityCompareNote),
  ];
}

/// Écart (m) en deçà duquel la distance de la montre n'est pas répétée à côté de celle affichée.
const double _sameDistance = 10;

/// Chiffres calculés par la montre, tels quels ; vide si elle n'en donne aucun.
List<Widget> watchLines(AppText t, WatchData w, Activity a, ActivityStats s) => [
  if (w.distance case final v? when (v - s.distance).abs() >= _sameDistance)
    DetailLine(
      label: t.watchDistance,
      value: '${formatKm(v)} ${t.unitKm}',
      note: t.watchDistanceNote,
    ),
  if (w.timer case final v?) DetailLine(label: t.watchTimer, value: formatSeconds(v)),
  if (w.vo2max case final v?)
    DetailLine(label: t.watchVo2max, value: '${formatMeters(v)} ${t.watchVo2maxUnit}'),
  if (w.aerobicEffect case final v?)
    DetailLine(label: t.watchAerobic, value: t.watchEffectValue(formatDecimal(v))),
  if (w.anaerobicEffect case final v?)
    DetailLine(label: t.watchAnaerobic, value: t.watchEffectValue(formatDecimal(v))),
  if (w.strideMeters case final v?)
    DetailLine(label: t.watchStride, value: '${formatDecimal(v, digits: 2)} ${t.unitMeters}'),
  if (w.stanceMs case final v?) DetailLine(label: t.watchStance, value: '${formatMeters(v)} ms'),
  if (w.oscillationCm case final v?)
    DetailLine(label: t.watchOscillation, value: '${formatDecimal(v)} cm'),
  if (w.verticalRatio case final v?)
    DetailLine(
      label: t.watchVerticalRatio,
      value: '${formatDecimal(v)} ${t.unitPercent}',
      note: t.watchVerticalRatioNote,
    ),
  if (a.points.first.odometer != null) SectionNote(t.watchMeasures),
];

/// Chiffres secondaires : temps total, vitesse ou allure max, arrêts, altitudes, effort, origine.
List<Widget> moreLines(AppText t, Activity a, ActivityStats s, ActivityInsights i) => [
  DetailLine(label: t.activityElapsed, value: formatSeconds(s.elapsed)),
  if (s.elapsed - s.moving >= 1)
    DetailLine(label: t.activityStopped, value: formatSeconds(s.elapsed - s.moving)),
  if (a.points.first.odometer case final meters? when meters >= _sameDistance)
    DetailLine(
      label: t.activityLead,
      value:
          '${formatMeters(meters)} ${t.unitMeters} · ${formatSeconds(a.watch?.leadSeconds ?? 0)}',
      note: t.activityLeadNote,
    ),
  if (showsSpeed(a.sport))
    DetailLine(
      label: t.activityMaxSpeed(chartSmoothingSeconds),
      value: '${s.maxSpeed > 0 ? formatKmh(s.maxSpeed) : unknownValue} ${t.unitKmh}',
    )
  else
    DetailLine(
      label: t.activityMaxPace(chartSmoothingSeconds),
      value: '${formatPace(s.maxSpeed > 0 ? 1000 / s.maxSpeed : null)} ${t.unitPace}',
    ),
  DetailLine(
    label: a.watch?.descent == null ? t.activityElevationLoss : t.activityElevationLossGarmin,
    value: '${formatMeters(s.elevationLoss)} ${t.unitMeters}',
  ),
  if (i.minElevation != null)
    DetailLine(
      label: t.activityElevationRange,
      value: '${formatMeters(i.minElevation)} · ${formatMeters(i.maxElevation)} ${t.unitMeters}',
    ),
  if (i.flatSpeed case final flat?)
    DetailLine(
      label: t.activityFlatPace,
      value: measure(t, a.sport, flat),
      note: t.activityFlatPaceNote,
    ),
  if (i.halves case (final first, final second))
    DetailLine(
      label: t.activityHalves,
      value: '${speedOrPace(a.sport, first)} · ${measure(t, a.sport, second)}',
    ),
  if (i.hrDrift case final drift?)
    DetailLine(
      label: t.activityDrift,
      value: '${formatDecimal(drift * 100)} ${t.unitPercent}',
      note: t.activityDriftNote,
    ),
  if (i.maxCadence != null)
    DetailLine(label: t.activityMaxCadence, value: '${i.maxCadence} ${cadenceUnit(t, a.sport)}'),
  if (i.maxPower != null)
    DetailLine(label: t.activityMaxPower, value: '${i.maxPower} ${t.unitWatts}'),
  DetailLine(label: t.activitySource(a.source), value: ''),
];
