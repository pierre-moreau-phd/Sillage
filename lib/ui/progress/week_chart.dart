/// Volume par semaine : la semaine choisie en chiffres, puis une barre par semaine.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../tokens.dart';

/// Distance de la semaine choisie (la dernière par défaut), son temps de déplacement et son
/// nombre de sorties ; dessous, la distance de chaque semaine en barres. Toucher une barre
/// choisit sa semaine.
class WeekVolume extends StatelessWidget {
  /// Crée le bloc ; [weeks] de la plus ancienne à la plus récente (`weeklyTotals`).
  const WeekVolume({
    super.key,
    required this.weeks,
    required this.selected,
    required this.onSelect,
  });

  /// Totaux par semaine, la dernière contient aujourd'hui.
  final List<WeekTotal> weeks;

  /// Indice de la semaine choisie dans [weeks].
  final int selected;

  /// Appelé avec l'indice de la barre touchée.
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final week = weeks[selected];
    final muted = text.bodyMedium?.copyWith(color: colors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          selected == weeks.length - 1 ? t.progressThisWeek : t.progressWeekOf(week.weekStart),
          style: text.titleSmall?.copyWith(color: colors.muted),
        ),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: formatKm(week.distance),
                style: figureStyle.copyWith(fontSize: SillageSizes.figure, color: colors.ink),
              ),
              TextSpan(text: ' ${t.unitKm}', style: muted),
            ],
          ),
        ),
        Text(t.progressWeekDetail(formatSeconds(week.moving), week.count), style: muted),
        const SizedBox(height: SillageSizes.gapLarge),
        LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              final i = (d.localPosition.dx / constraints.maxWidth * weeks.length).floor();
              onSelect(i.clamp(0, weeks.length - 1));
            },
            child: CustomPaint(
              size: Size(constraints.maxWidth, SillageSizes.chartHeight),
              painter: WeekBarsPainter(
                distances: [for (final w in weeks) w.distance],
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
            Text(t.progressDateShort(weeks.first.weekStart), style: text.labelSmall),
            Text(t.progressDateShort(weeks.last.weekStart), style: text.labelSmall),
          ],
        ),
      ],
    );
  }
}

/// Une barre par semaine, hauteur proportionnelle à la distance (la plus grande touche le
/// haut). Semaine vide : un petit repère. La semaine choisie est pleine, les autres pâles.
class WeekBarsPainter extends CustomPainter {
  /// Crée le dessin.
  const WeekBarsPainter({
    required this.distances,
    required this.selected,
    required this.color,
    required this.emptyColor,
  });

  /// Distance de chaque semaine, en mètres.
  final List<double> distances;

  /// Indice de la barre choisie.
  final int selected;

  /// Couleur des barres.
  final Color color;

  /// Couleur du repère d'une semaine vide.
  final Color emptyColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (distances.isEmpty) return;
    final top = distances.fold(0.0, math.max);
    final slot = size.width / distances.length;
    final width = slot * 0.6;
    for (var i = 0; i < distances.length; i++) {
      final d = distances[i];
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
  bool shouldRepaint(WeekBarsPainter old) =>
      old.selected != selected ||
      old.color != color ||
      old.emptyColor != emptyColor ||
      !_same(old.distances, distances);

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
