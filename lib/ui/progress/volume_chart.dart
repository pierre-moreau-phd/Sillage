/// Volume par semaine ou par mois : la période choisie en chiffres, puis une barre par période.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../tokens.dart';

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

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final period = periods[selected];
    final muted = text.titleSmall?.copyWith(color: colors.muted);
    String edge(DateTime d) => months ? DateFormat.yMMM('fr').format(d) : t.progressDateShort(d);
    Widget choice(VolumeMetric m, String label, String value, String unit) => Expanded(
      child: InkWell(
        onTap: () => onMetric(m),
        borderRadius: BorderRadius.circular(SillageSizes.radius),
        child: Container(
          padding: const EdgeInsets.all(SillageSizes.gap),
          decoration: BoxDecoration(
            color: m == metric ? colors.primarySoft : null,
            borderRadius: BorderRadius.circular(SillageSizes.radius),
          ),
          child: Semantics(
            button: true,
            selected: m == metric,
            child: Figure(label: label, value: value, unit: unit, size: SillageSizes.figureSmall),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${_title(t, period)} · ${t.progressCount(period.count)}', style: muted),
        const SizedBox(height: SillageSizes.gap),
        Row(
          children: [
            choice(VolumeMetric.distance, t.figureDistance, formatKm(period.distance), t.unitKm),
            choice(VolumeMetric.time, t.figureDuration, formatSeconds(period.moving), ''),
            choice(
              VolumeMetric.climb,
              period.elevationPartial ? t.figureElevationPartial : t.figureElevation,
              formatMeters(period.elevationGain),
              t.unitMeters,
            ),
          ],
        ),
        const SizedBox(height: SillageSizes.gapLarge),
        LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              final i = (d.localPosition.dx / constraints.maxWidth * periods.length).floor();
              onSelect(i.clamp(0, periods.length - 1));
            },
            child: CustomPaint(
              size: Size(constraints.maxWidth, SillageSizes.chartHeight),
              painter: BarsPainter(
                values: [for (final p in periods) _value(p)],
                selected: selected,
                color: colors.primary,
                emptyColor: colors.line,
              ),
            ),
          ),
        ),
        const SizedBox(height: SillageSizes.gap),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(edge(periods.first.start), style: text.labelSmall),
            Text(edge(periods.last.start), style: text.labelSmall),
          ],
        ),
      ],
    );
  }
}

/// Une barre par période, hauteur proportionnelle à sa valeur (la plus grande touche le haut).
/// Période vide : un petit repère. La période choisie est pleine, les autres pâles.
class BarsPainter extends CustomPainter {
  /// Crée le dessin.
  const BarsPainter({
    required this.values,
    required this.selected,
    required this.color,
    required this.emptyColor,
  });

  /// Valeur de chaque période.
  final List<double> values;

  /// Indice de la barre choisie.
  final int selected;

  /// Couleur des barres.
  final Color color;

  /// Couleur du repère d'une période vide.
  final Color emptyColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final top = values.fold(0.0, math.max);
    final slot = size.width / values.length;
    final width = slot * 0.6;
    for (var i = 0; i < values.length; i++) {
      final d = values[i];
      final left = i * slot + (slot - width) / 2;
      if (d <= 0 || top <= 0) {
        final rect = Rect.fromLTWH(
          left,
          size.height - SillageSizes.barEmpty,
          width,
          SillageSizes.barEmpty,
        );
        canvas.drawRect(rect, Paint()..color = emptyColor);
        continue;
      }
      final h = math.max(d / top * size.height, SillageSizes.barEmpty);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, size.height - h, width, h),
        topLeft: const Radius.circular(SillageSizes.barRadius),
        topRight: const Radius.circular(SillageSizes.barRadius),
      );
      final alpha = i == selected ? 1.0 : SillageOpacity.bar;
      canvas.drawRRect(rect, Paint()..color = color.withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(BarsPainter old) =>
      old.selected != selected ||
      old.color != color ||
      old.emptyColor != emptyColor ||
      !_same(old.values, values);

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
