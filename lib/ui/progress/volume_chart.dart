/// Volume par semaine ou par mois : la période choisie en chiffres, puis une barre par période.
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../tokens.dart';
import 'bars_painter.dart';

/// Mesure dessinée en barres.
enum VolumeMetric {
  /// Distance.
  distance,

  /// Temps de déplacement.
  time,

  /// Dénivelé positif.
  climb,
}

/// Distance, durée et dénivelé de la période choisie (la dernière par défaut) et son nombre de
/// sorties ; dessous, une barre par période. Toucher une barre choisit sa période ; toucher un
/// chiffre choisit ce que les barres mesurent.
class PeriodVolume extends StatelessWidget {
  /// Crée le bloc ; [periods] de la plus ancienne à la plus récente.
  const PeriodVolume({
    super.key,
    required this.periods,
    required this.months,
    required this.selected,
    required this.metric,
    required this.onSelect,
    required this.onMetric,
    required this.onMonths,
  });

  /// Totaux par période, la dernière contient aujourd'hui.
  final List<PeriodTotal> periods;

  /// Périodes d'un mois ; sinon d'une semaine.
  final bool months;

  /// Indice de la période choisie dans [periods].
  final int selected;

  /// Mesure dessinée.
  final VolumeMetric metric;

  /// Appelé avec l'indice de la barre touchée.
  final ValueChanged<int> onSelect;

  /// Appelé avec la mesure touchée.
  final ValueChanged<VolumeMetric> onMetric;

  /// Appelé avec vrai pour des mois, faux pour des semaines.
  final ValueChanged<bool> onMonths;

  double _value(PeriodTotal p) => switch (metric) {
    VolumeMetric.distance => p.distance,
    VolumeMetric.time => p.moving,
    VolumeMetric.climb => p.elevationGain ?? 0,
  };

  String _title(AppText t, PeriodTotal p) {
    final current = selected == periods.length - 1;
    if (months) return current ? t.progressThisMonth : DateFormat.yMMMM('fr').format(p.start);
    return current ? t.progressThisWeek : t.progressWeekOf(p.start);
  }

  /// Valeur courte posée sur le graphique : km, « 5 h 12 » ou mètres.
  String _short(AppText t, double v) => switch (metric) {
    VolumeMetric.distance => formatDecimal(v / 1000),
    VolumeMetric.time => t.progressHours(v ~/ 3600, '${v ~/ 60 % 60}'.padLeft(2, '0')),
    VolumeMetric.climb => formatMeters(v),
  };

  /// Dates sous les barres : la première en entier, puis chaque nouveau mois.
  List<String?> _ticks() {
    final month = DateFormat.MMM('fr');
    return [
      for (final (i, p) in periods.indexed)
        if (i == 0)
          (months ? DateFormat.yMMM('fr') : DateFormat.MMMd('fr')).format(p.start)
        else
          p.start.month == periods[i - 1].start.month ? null : month.format(p.start),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final period = periods[selected];
    Widget choice(VolumeMetric m, String label, String value, String unit) => Expanded(
      child: Semantics(
        button: true,
        selected: m == metric,
        child: Material(
          color: m == metric ? colors.primarySoft : colors.background,
          borderRadius: BorderRadius.circular(SillageSizes.radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onMetric(m),
            child: Padding(
              padding: const EdgeInsets.all(SillageSizes.gap * 1.5),
              child: Figure(label: label, value: value, unit: unit, size: SillageSizes.figureRow),
            ),
          ),
        ),
      ),
    );
    final values = [for (final p in periods) _value(p)];
    final small = text.bodySmall!.copyWith(color: colors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_title(t, period)} · ${t.progressCount(period.count)}',
                  style: text.bodyMedium?.copyWith(color: colors.muted),
                ),
              ),
              _PeriodSwitch(months: months, onMonths: onMonths),
            ],
          ),
        ),
        // Les textes des trois chiffres tombent sur la marge de l'écran, pas leur fond.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: SillageSizes.gap / 2),
          child: Row(
            children: [
              choice(VolumeMetric.distance, t.figureDistance, formatKm(period.distance), t.unitKm),
              choice(VolumeMetric.time, t.figureDuration, formatSeconds(period.moving), ''),
              choice(
                VolumeMetric.climb,
                period.elevationPartial ? t.figureElevationPartial : t.figureClimb,
                formatMeters(period.elevationGain),
                t.unitMeters,
              ),
            ],
          ),
        ),
        const SizedBox(height: SillageSizes.gap),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
          child: LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                final i = (d.localPosition.dx / constraints.maxWidth * periods.length).floor();
                onSelect(i.clamp(0, periods.length - 1));
              },
              child: CustomPaint(
                size: Size(constraints.maxWidth, SillageSizes.volumeChart),
                painter: BarsPainter(
                  values: values,
                  selected: selected,
                  color: colors.primary,
                  emptyColor: colors.line,
                  notes: BarNotes(
                    value: (v) => _short(t, v),
                    average: (v) => t.progressAverage(_short(t, v)),
                    ticks: _ticks(),
                    style: small,
                    ink: colors.ink,
                    background: colors.background,
                    scaler: MediaQuery.textScalerOf(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// « Semaines · Mois » : la période choisie en couleur.
class _PeriodSwitch extends StatelessWidget {
  const _PeriodSwitch({required this.months, required this.onMonths});

  final bool months;
  final ValueChanged<bool> onMonths;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    Widget option(String label, {required bool value}) => Semantics(
      selected: value == months,
      child: TextButton(
        onPressed: () => onMonths(value),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: SillageSizes.gap),
          minimumSize: const Size(0, SillageSizes.mapButton),
          foregroundColor: value == months ? colors.primary : colors.muted,
          textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: value == months ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        child: Text(label),
      ),
    );
    return Transform.translate(
      offset: const Offset(SillageSizes.gap, 0), // le texte, pas sa marge, au bord de l'écran
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [option(t.progressWeeks, value: false), option(t.progressMonths, value: true)],
      ),
    );
  }
}
