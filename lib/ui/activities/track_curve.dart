/// Courbes empilées du détail : mêmes repères de distance de haut en bas.
library;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// Colonne de courbes sur une grille verticale commune, graduée en km sous la dernière.
class CurveStack extends StatelessWidget {
  /// Crée la colonne ; [length] : distance totale en mètres.
  const CurveStack({super.key, required this.length, required this.unit, required this.children});

  /// Distance totale (m).
  final double length;

  /// Unité des graduations (km).
  final String unit;

  /// Légendes et courbes.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final style = Theme.of(context).textTheme.bodySmall!.copyWith(color: colors.muted);
    final foot = MediaQuery.textScalerOf(context).scale(SillageSizes.chartTicks);
    return CustomPaint(
      painter: _GridPainter(
        length: length,
        unit: unit,
        foot: foot,
        line: colors.line,
        style: style,
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: foot),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
  }
}

/// Écart entre deux graduations (km) pour [km] kilomètres : 1, 2 ou 5 fois une puissance de 10,
/// six graduations au plus.
double tickStep(double km) {
  for (var scale = 0.1; ; scale *= 10) {
    for (final step in [scale, 2 * scale, 5 * scale]) {
      if (km / step <= 6) return step;
    }
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter({
    required this.length,
    required this.unit,
    required this.foot,
    required this.line,
    required this.style,
  });

  final double length, foot;
  final String unit;
  final Color line;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final km = length / 1000;
    if (km <= 0) return;
    final step = tickStep(km);
    final last = (km / step + 1e-9).floor();
    final stroke = Paint()
      ..color = line
      ..strokeWidth = SillageSizes.chartGrid;
    for (var i = 0; i <= last; i++) {
      final x = i * step / km * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height - foot), stroke);
      final number = step >= 1
          ? '${(i * step).round()}'
          : (i * step).toStringAsFixed(1).replaceAll('.', ',');
      final text = TextPainter(
        text: TextSpan(text: i == last ? '$number $unit' : number, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      // Centré sous son repère, sans sortir du cadre.
      final left = (x - text.width / 2).clamp(0.0, size.width - text.width);
      text
        ..paint(canvas, Offset(left, size.height - text.height))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.length != length || old.line != line || old.style != style || old.foot != foot;
}

/// Une courbe : ligne et aire de [color] ; un trou où la valeur manque.
class TrackCurve extends StatelessWidget {
  /// Crée la courbe.
  const TrackCurve({
    super.key,
    required this.points,
    required this.length,
    required this.bounds,
    required this.color,
    this.invert = false,
    this.mark,
  });

  /// Points : distance (m, croissante), valeur.
  final List<(double x, double? y)> points;

  /// Distance totale (m), largeur de l'axe.
  final double length;

  /// Bornes de l'axe des valeurs.
  final (double lo, double hi) bounds;

  /// Couleur.
  final Color color;

  /// Petites valeurs en haut (allure : plus rapide en haut).
  final bool invert;

  /// Valeur marquée d'un pointillé (moyenne) ; null : aucune.
  final double? mark;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, SillageSizes.curve),
    painter: _CurvePainter(this, SillageColors.of(context).ink),
  );
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter(this.curve, this.ink);

  final TrackCurve curve;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final (lo, hi) = curve.bounds;
    final span = curve.length > 0 ? curve.length : 1.0;
    double px(double x) => x / span * size.width;
    double py(double y) {
      final f = (y.clamp(lo, hi) - lo) / (hi - lo);
      return (curve.invert ? f : 1 - f) * size.height;
    }

    final stroke = Paint()
      ..color = curve.color
      ..strokeWidth = SillageSizes.chartLine
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final area = Paint()..color = curve.color.withValues(alpha: SillageOpacity.chartFill);
    // Une suite de points sans trou = un morceau de courbe, rempli jusqu'au bas.
    var run = <Offset>[];
    void flush() {
      if (run.length >= 2) {
        final path = Path()..addPolygon(run, false);
        final filled = Path.from(path)
          ..lineTo(run.last.dx, size.height)
          ..lineTo(run.first.dx, size.height)
          ..close();
        canvas
          ..drawPath(filled, area)
          ..drawPath(path, stroke);
      }
      run = [];
    }

    for (final (x, y) in curve.points) {
      y == null ? flush() : run.add(Offset(px(x), py(y)));
    }
    flush();

    final mark = curve.mark;
    if (mark != null && mark >= lo && mark <= hi) dashedLine(canvas, size.width, py(mark), ink);
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      !identical(old.curve.points, curve.points) ||
      old.curve.color != curve.color ||
      old.curve.bounds != curve.bounds ||
      old.ink != ink;
}

/// Pointillé horizontal à la hauteur [y], sur [width].
void dashedLine(Canvas canvas, double width, double y, Color color) {
  const dash = SillageSizes.gap / 2;
  final paint = Paint()
    ..color = color
    ..strokeWidth = SillageSizes.chartGrid;
  for (var x = 0.0; x < width; x += 2 * dash) {
    canvas.drawLine(Offset(x, y), Offset(x + dash, y), paint);
  }
}
