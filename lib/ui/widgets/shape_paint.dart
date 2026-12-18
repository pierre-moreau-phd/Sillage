/// Dessin en petit de la forme d'un ou plusieurs tracés.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../sport_text.dart';
import '../tokens.dart';

/// Pastille d'une sortie : la forme de son tracé et son arrivée, ou l'icône du sport si le tracé
/// est illisible ; vide tant que les formes se lisent ([ready] faux).
class ShapeThumb extends StatelessWidget {
  /// Crée la pastille.
  const ShapeThumb({super.key, required this.shape, required this.sport, this.ready = true});

  /// Forme du tracé ; null : pas encore lue, ou illisible.
  final TrackShape? shape;

  /// Sport (icône de remplacement).
  final Sport sport;

  /// Vrai quand les formes ont été lues.
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    return Container(
      width: SillageSizes.shapeTile,
      height: SillageSizes.shapeTile,
      decoration: BoxDecoration(
        color: colors.primarySoft,
        borderRadius: BorderRadius.circular(SillageSizes.radius),
      ),
      child: switch (shape) {
        final shape? => CustomPaint(
          painter: ShapePainter(
            lines: [shape.points],
            color: colors.primary,
            width: SillageSizes.shapeLine,
            end: colors.track,
          ),
        ),
        null when ready => Icon(sportIcon(sport), color: colors.primary),
        null => null,
      },
    );
  }
}

/// Trace [lines] (mètres, y vers le nord) à la même échelle, centrées dans la place donnée.
class ShapePainter extends CustomPainter {
  /// Crée le dessin ; [end] : couleur du point d'arrivée de la première ligne, null sans point.
  const ShapePainter({
    required this.lines,
    required this.color,
    required this.width,
    this.end,
    this.margin = SillageSizes.gap,
  });

  /// Lignes à tracer.
  final List<List<(double x, double y)>> lines;

  /// Couleur et épaisseur du trait.
  final Color color;

  /// Épaisseur du trait.
  final double width;

  /// Couleur du point d'arrivée.
  final Color? end;

  /// Marge autour du dessin.
  final double margin;

  @override
  void paint(Canvas canvas, Size size) {
    var left = double.infinity, bottom = double.infinity;
    var right = double.negativeInfinity, top = double.negativeInfinity;
    for (final line in lines) {
      for (final (x, y) in line) {
        left = math.min(left, x);
        right = math.max(right, x);
        bottom = math.min(bottom, y);
        top = math.max(top, y);
      }
    }
    if (left > right) return;
    final area = (Offset.zero & size).deflate(margin);
    // Au moins 1 m : un tracé sur place reste un point au centre.
    final scale = area.shortestSide / math.max(1, math.max(right - left, top - bottom));
    final middle = Offset((left + right) / 2, (bottom + top) / 2);
    Offset at((double, double) p) =>
        area.center + Offset((p.$1 - middle.dx) * scale, (middle.dy - p.$2) * scale);
    final stroke = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final line in lines) {
      if (line.length < 2) continue;
      canvas.drawPath(Path()..addPolygon([for (final p in line) at(p)], false), stroke);
    }
    if (end case final end? when lines.first.isNotEmpty) {
      canvas.drawCircle(at(lines.first.last), SillageSizes.shapeDot, Paint()..color = end);
    }
  }

  @override
  bool shouldRepaint(ShapePainter old) =>
      old.color != color || old.end != end || !identical(old.lines.firstOrNull, lines.firstOrNull);
}
