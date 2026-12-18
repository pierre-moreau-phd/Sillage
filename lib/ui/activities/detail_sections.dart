/// Briques du détail d'une activité : chiffres clés, titres de bloc, lignes.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../tokens.dart';
import 'activity_detail_data.dart';
import 'activity_text.dart';

/// Distance et durée (déplacement) en grand ; dessous, allure ou vitesse moyenne, D+ (du GPS ou
/// de Garmin), puis ce que la sortie a mesuré d'autre (cardio, cadence, puissance, montre).
class KeyFigures extends StatelessWidget {
  /// Crée les chiffres clés.
  const KeyFigures({
    super.key,
    required this.stats,
    required this.sport,
    this.watch,
    this.insights,
  });

  /// Statistiques.
  final ActivityStats stats;

  /// Sport.
  final Sport sport;

  /// Chiffres de la montre : dénivelé, calories, charge.
  final WatchData? watch;

  /// Analyse du tracé : cadence et puissance.
  final ActivityInsights? insights;

  /// Chiffres secondaires par rangée ; un de moins en grands caractères.
  static const _perRow = 4;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final (s, i, w) = (stats, insights, watch);
    final items = [
      (speedOrPaceLabel(t, sport), speedOrPace(sport, s.avgSpeed), speedOrPaceUnit(t, sport)),
      (
        w?.ascent == null ? t.figureElevation : t.figureElevationGarmin,
        formatMeters(s.elevationGain),
        t.unitMeters,
      ),
      if (s.avgHr != null) (t.activityAvgHr, '${s.avgHr}', t.activityHrUnit),
      if (s.maxHr != null) (t.activityMaxHr, '${s.maxHr}', t.activityHrUnit),
      if (i?.avgCadence != null) (t.figureCadence, '${i!.avgCadence}', cadenceUnit(t, sport)),
      if (i?.avgPower != null) (t.figurePower, '${i!.avgPower}', t.unitWatts),
      if (w?.calories != null) (t.figureCalories, '${w!.calories}', t.unitKcal),
      if (w?.trainingLoad != null) (t.figureLoad, formatMeters(w!.trainingLoad), ''),
    ];
    final columns = MediaQuery.textScalerOf(context).scale(1) > 1.15 ? _perRow - 1 : _perRow;
    Widget big(String label, String value, String unit) => Expanded(
      child: Figure(label: label, value: value, unit: unit, size: SillageSizes.figureHero),
    );
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            big(t.figureDistance, formatKm(s.distance), t.unitKm),
            const SizedBox(width: SillageSizes.gap * 1.5),
            big(t.figureDuration, formatSeconds(s.moving), ''),
          ],
        ),
        for (var from = 0; from < items.length; from += columns)
          Padding(
            padding: const EdgeInsets.only(top: SillageSizes.page * 1.25),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: SillageSizes.gap,
              children: [
                for (var k = from; k < from + columns; k++)
                  Expanded(
                    child: switch (items.elementAtOrNull(k)) {
                      (final label, final value, final unit) => Figure(
                        label: label,
                        value: value,
                        unit: unit,
                        size: SillageSizes.figureRow,
                      ),
                      null => const SizedBox.shrink(),
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Titre d'un bloc, et une précision à droite.
class SectionTitle extends StatelessWidget {
  /// Crée le titre.
  const SectionTitle(this.text, {super.key, this.trailing, this.highlight = false});

  /// Texte.
  final String text;

  /// Précision à droite (unité, nombre de records).
  final String? trailing;

  /// Précision mise en avant (records battus).
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: SillageSizes.gapLarge * 1.4, bottom: SillageSizes.gap),
      // Précision calée à droite, ou dessous si les deux ne tiennent pas sur une ligne.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: SillageSizes.gap,
        children: [
          Text(
            text,
            style: theme.titleLarge?.copyWith(
              fontSize: SillageSizes.blockTitle,
              color: colors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (trailing case final trailing?)
            Text(
              trailing,
              style: theme.bodySmall?.copyWith(
                fontSize: SillageSizes.unitMin,
                color: highlight ? colors.track : colors.muted,
                fontWeight: highlight ? FontWeight.w600 : null,
              ),
            ),
        ],
      ),
    );
  }
}

/// Ligne simple : icône, libellé, valeur à droite, précision en dessous.
class DetailLine extends StatelessWidget {
  /// Crée la ligne.
  const DetailLine({
    super.key,
    this.icon,
    required this.label,
    required this.value,
    this.note,
    this.onTap,
  });

  /// Icône à gauche.
  final IconData? icon;

  /// Libellé.
  final String label;

  /// Valeur.
  final String value;

  /// Précision discrète sous le libellé.
  final String? note;

  /// Toucher (null : inerte).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: SillageSizes.row),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: SillageSizes.gap),
          child: Row(
            children: [
              if (icon case final icon?) ...[
                Icon(icon, color: colors.primary),
                const SizedBox(width: SillageSizes.gap * 1.5),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: text.bodyLarge?.copyWith(
                        color: colors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (note case final note?)
                      Text(
                        note,
                        style: text.bodySmall?.copyWith(
                          fontSize: SillageSizes.unitMin,
                          color: colors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: SillageSizes.gap * 1.5),
              Text(
                value,
                style: figureStyle.copyWith(
                  fontSize: text.titleMedium?.fontSize,
                  color: colors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [lines] séparées par un trait fin.
List<Widget> divided(List<Widget> lines) => [
  for (final (i, line) in lines.indexed) ...[if (i > 0) const Divider(), line],
];

/// Passages sur les segments : nom, temps, rang. [onOpen] null : lignes inertes.
List<Widget> effortLines(AppText t, List<EffortLine> efforts, ValueChanged<String>? onOpen) =>
    divided([
      for (final e in efforts)
        DetailLine(
          icon: Icons.linear_scale,
          label: e.name,
          value: formatSeconds(e.seconds),
          note: e.rank > 0 ? t.activitySegmentRank(e.rank, e.count) : null,
          onTap: onOpen == null ? null : () => onOpen(e.segmentId),
        ),
    ]);
