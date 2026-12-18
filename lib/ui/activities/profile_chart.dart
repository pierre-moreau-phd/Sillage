/// Courbe le long de la distance (profil d'altitude, allure, vitesse), dessinée par un
/// `CustomPainter` : pas de bibliothèque de graphiques pour une ligne et deux graduations.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../tokens.dart';

/// Bornes de l'axe des valeurs de [points] : leur minimum et leur maximum, écartés d'au moins
/// [minSpan] et jamais égaux ; null sans valeur. [clip] : les 2e et 98e centiles à la place quand
/// quelques valeurs aberrantes écraseraient la courbe (étendue plus de 1,6 fois plus grande).
(double lo, double hi)? axisBounds(
  List<(double, double?)> points, {
  required double minSpan,
  required bool clip,
}) {
  final ys = [for (final (_, y) in points) ?y]..sort();
  if (ys.isEmpty) return null;
  var (lo, hi) = (ys.first, ys.last);
  if (clip && ys.length >= 10) {
    final low = ys[(ys.length * 0.02).floor()];
    final high = ys[math.max(0, (ys.length * 0.98).ceil() - 1)];
    if (hi - lo > 1.6 * (high - low)) (lo, hi) = (low, high);
  }
  if (hi - lo < minSpan) {
    final mid = (hi + lo) / 2;
    (lo, hi) = (mid - minSpan / 2, mid + minSpan / 2);
  }
  return (lo, hi == lo ? lo + 1 : hi);
}

/// Courbe de [points] (distance en m, valeur ; valeur null = trou, par exemple à l'arrêt).
///
/// Graduations : valeurs basse et haute de l'axe, 0 et la distance totale en km.
/// [invertY] : petites valeurs en haut (allure : plus rapide en haut). [clipOutliers] : axe
/// sans les valeurs aberrantes ([axisBounds]), qui touchent alors le bord (une allure de 40 min/km
/// pendant un arrêt n'écrase pas le reste). [minSpan] : écart minimal de l'axe, pour qu'un
/// profil presque plat ne ressemble pas à une montagne. [highlight] : portion (m) sur fond doux.
class ProfileChart extends StatelessWidget {
  /// Crée la courbe.
  const ProfileChart({
    super.key,
    required this.points,
    required this.formatY,
    required this.unit,
    required this.xUnit,
    this.invertY = false,
    this.clipOutliers = false,
    this.minSpan = 0,
    this.highlight,
    this.startLabel = '0',
    this.endLabel,
    this.dots = false,
  });

  /// Points (distance croissante).
  final List<(double x, double? y)> points;

  /// Mise en forme d'une valeur de l'axe vertical.
  final String Function(double y) formatY;

  /// Unité de l'axe vertical, après la valeur haute.
  final String unit;

  /// Unité de la distance (km), après la distance totale.
  final String xUnit;

  /// Petites valeurs en haut.
  final bool invertY;

  /// Axe borné aux 2e et 98e centiles.
  final bool clipOutliers;

  /// Écart minimal de l'axe vertical.
  final double minSpan;

  /// Portion surlignée (distances de début et de fin, en m).
  final (double, double)? highlight;

  /// Graduation de gauche.
  final String startLabel;

  /// Graduation de droite ; la distance totale par défaut.
  final String? endLabel;

  /// Marquer chaque point (une sortie d'une courbe de tendance).
  final bool dots;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final style = Theme.of(context).textTheme.labelSmall!.copyWith(color: colors.muted);
    final bounds = axisBounds(points, minSpan: minSpan, clip: clipOutliers);
    if (points.length < 2 || bounds == null) return const SizedBox.shrink();
    final (lo, hi) = bounds;
    final km = endLabel ?? '${formatKm(points.last.$1)} $xUnit';
    return SizedBox(
      height: SillageSizes.chart,
      width: double.infinity,
      child: CustomPaint(
        painter: _ChartPainter(
          points: points,
          lo: lo,
          hi: hi,
          invertY: invertY,
          highlight: highlight,
          topLabel: '${formatY(invertY ? lo : hi)} $unit',
          bottomLabel: formatY(invertY ? hi : lo),
          startLabel: startLabel,
          endLabel: km,
          dots: dots,
          style: style,
          line: colors.track,
          // Tendance : pas d'aire sous la courbe, l'axe ne part pas de zéro.
          fill: colors.track.withValues(alpha: dots ? 0 : SillageOpacity.chartFill),
          band: colors.primarySoft,
          grid: colors.line,
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.points,
    required this.lo,
    required this.hi,
    required this.invertY,
    required this.highlight,
    required this.topLabel,
    required this.bottomLabel,
    required this.startLabel,
    required this.endLabel,
    required this.dots,
    required this.style,
    required this.line,
    required this.fill,
    required this.band,
    required this.grid,
  });

  final List<(double, double?)> points;
  final double lo, hi;
  final bool invertY;
  final (double, double)? highlight;
  final String topLabel, bottomLabel, startLabel, endLabel;
  final bool dots;
  final TextStyle style;
  final Color line, fill, band, grid;

  TextPainter _text(String s) => TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final top = _text(topLabel), bottom = _text(bottomLabel);
    final start = _text(startLabel), end = _text(endLabel);
    const gap = SillageSizes.gap / 2;
    // Largeur fixe des graduations (au moins) : altitude et allure, l'une sous l'autre,
    // partagent le même axe des distances (décision S5).
    final plot = Rect.fromLTRB(
      math.max(SillageSizes.chartLabelWidth, math.max(top.width, bottom.width)) + gap,
      top.height / 2,
      size.width,
      size.height - end.height - gap,
    );
    // Axe depuis 0 : la courbe commence plus loin si le GPS est arrivé après le départ.
    final x0 = dots ? points.first.$1 : 0.0, x1 = points.last.$1;
    final xSpan = x1 > x0 ? x1 - x0 : 1.0;
    double px(double x) => plot.left + (x - x0) / xSpan * plot.width;
    double py(double y) {
      final f = ((y.clamp(lo, hi) - lo) / (hi - lo)).toDouble();
      return invertY ? plot.top + f * plot.height : plot.bottom - f * plot.height;
    }

    if (highlight case (final a, final b)) {
      canvas.drawRect(Rect.fromLTRB(px(a), plot.top, px(b), plot.bottom), Paint()..color = band);
    }
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = SillageSizes.chartGrid;
    canvas
      ..drawLine(plot.topLeft, plot.topRight, gridPaint)
      ..drawLine(plot.bottomLeft, plot.bottomRight, gridPaint);

    // Une suite de points sans trou = un morceau de courbe, rempli jusqu'au bas.
    final stroke = Paint()
      ..color = line
      ..strokeWidth = SillageSizes.chartLine
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final area = Paint()..color = fill;
    var run = <Offset>[];
    void flush() {
      if (run.length >= 2) {
        final path = Path()..addPolygon(run, false);
        final filled = Path.from(path)
          ..lineTo(run.last.dx, plot.bottom)
          ..lineTo(run.first.dx, plot.bottom)
          ..close();
        canvas
          ..drawPath(filled, area)
          ..drawPath(path, stroke);
      }
      run = [];
    }

    for (final (x, y) in points) {
      if (y == null) {
        flush();
      } else {
        run.add(Offset(px(x), py(y)));
        if (dots) canvas.drawCircle(run.last, SillageSizes.chartDot, Paint()..color = line);
      }
    }
    flush();

    top.paint(canvas, Offset.zero);
    bottom.paint(canvas, Offset(0, plot.bottom - bottom.height));
    start.paint(canvas, Offset(plot.left, plot.bottom + gap));
    end.paint(canvas, Offset(size.width - end.width, plot.bottom + gap));
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      !identical(old.points, points) ||
      old.highlight != highlight ||
      old.startLabel != startLabel ||
      old.endLabel != endLabel ||
      old.lo != lo ||
      old.hi != hi ||
      old.line != line ||
      old.style != style;
}
