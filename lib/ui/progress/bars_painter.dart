/// Graphique en barres : une barre par période, et les valeurs utiles écrites dessus.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../activities/track_curve.dart' show dashedLine;
import '../tokens.dart';

/// Textes du graphique : valeur de la plus grande barre et de la barre choisie, moyenne de toutes
/// les périodes dessinées (vides comprises), dates sous les barres.
class BarNotes {
  /// Crée les textes.
  const BarNotes({
    required this.value,
    required this.average,
    required this.ticks,
    required this.style,
    required this.ink,
    required this.background,
    required this.scaler,
  });

  /// Valeur courte d'une barre.
  final String Function(double) value;

  /// Légende du trait de la moyenne.
  final String Function(double) average;

  /// Date sous chaque barre ; null : rien.
  final List<String?> ticks;

  /// Style des textes ; [ink] : couleur du trait de la moyenne, [background] : fond sous un texte.
  final TextStyle style;

  /// Couleur du trait et de la légende de la moyenne.
  final Color ink;

  /// Couleur de l'écran.
  final Color background;

  /// Taille des caractères du téléphone.
  final TextScaler scaler;
}

/// Une barre par période, hauteur proportionnelle à sa valeur (la plus grande touche le haut).
/// Période vide : un petit repère. La période choisie est pleine, les autres pâles.
class BarsPainter extends CustomPainter {
  /// Crée le dessin ; [notes] null : barres seules.
  const BarsPainter({
    required this.values,
    required this.selected,
    required this.color,
    required this.emptyColor,
    this.notes,
  });

  /// Valeur de chaque période.
  final List<double> values;

  /// Indice de la barre choisie.
  final int selected;

  /// Couleur des barres.
  final Color color;

  /// Couleur du repère d'une période vide.
  final Color emptyColor;

  /// Textes ; null : aucun.
  final BarNotes? notes;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final notes = this.notes;
    final top = values.fold(0.0, math.max);
    final slot = size.width / values.length;
    final width = slot * _barShare;
    // Place des valeurs au-dessus et des dates dessous.
    final head = notes == null ? 0.0 : notes.scaler.scale(SillageSizes.chartValue);
    final foot = notes == null ? 0.0 : notes.scaler.scale(SillageSizes.chartTicks);
    final base = size.height - foot;
    double height(double v) =>
        v <= 0 || top <= 0 ? 0 : math.max(v / top * (base - head), SillageSizes.barEmpty);
    double left(int i) => i * slot + (slot - width) / 2;
    for (final (i, v) in values.indexed) {
      final h = height(v);
      if (h == 0) {
        canvas.drawRect(
          Rect.fromLTWH(left(i), base - SillageSizes.barEmpty, width, SillageSizes.barEmpty),
          Paint()..color = emptyColor,
        );
        continue;
      }
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(left(i), base - h, width, h),
          topLeft: const Radius.circular(SillageSizes.barRadius),
          topRight: const Radius.circular(SillageSizes.barRadius),
        ),
        Paint()..color = color.withValues(alpha: i == selected ? 1 : SillageOpacity.bar),
      );
    }
    if (notes == null) return;
    _ticks(canvas, size, notes, base, left);
    if (top <= 0) return;

    final heights = [for (final v in values) height(v)];
    final mean = values.reduce((a, b) => a + b) / values.length;
    if (values.where((v) => v > 0).length > 1) {
      _average(canvas, size, notes, mean, base - height(mean), slot, heights, base);
    }
    final best = values.indexOf(top);
    void value(int i, Color color) {
      final text = _text(notes.value(values[i]), notes, color, FontWeight.w600);
      final x = (left(i) + width / 2 - text.width / 2).clamp(0.0, size.width - text.width);
      final y = base - heights[i] - text.height - 1;
      // Fond de l'écran : le trait de la moyenne ne barre pas le chiffre.
      canvas.drawRect(
        Rect.fromLTWH(x, y, text.width, text.height),
        Paint()..color = notes.background,
      );
      text.paint(canvas, Offset(x, y));
    }

    if (best != selected) value(best, notes.style.color!);
    if (values[selected] > 0) value(selected, color);
  }

  static const _barShare = 0.78;

  static TextPainter _text(String s, BarNotes notes, Color color, [FontWeight? weight]) =>
      TextPainter(
        text: TextSpan(
          text: s,
          style: notes.style.copyWith(color: color, fontWeight: weight),
        ),
        textDirection: TextDirection.ltr,
        textScaler: notes.scaler,
      )..layout();

  /// Dates : chacune au bord gauche de sa barre, sautée si elle toucherait la précédente.
  void _ticks(Canvas canvas, Size size, BarNotes notes, double base, double Function(int) left) {
    canvas.drawLine(
      Offset(0, base),
      Offset(size.width, base),
      Paint()
        ..color = emptyColor
        ..strokeWidth = SillageSizes.chartGrid,
    );
    var free = 0.0;
    for (final (i, tick) in notes.ticks.indexed) {
      if (tick == null) continue;
      final text = _text(tick, notes, notes.style.color!);
      final x = left(i);
      if (x < free || x + text.width > size.width) continue;
      text.paint(canvas, Offset(x, size.height - text.height));
      free = x + text.width + SillageSizes.gap;
    }
  }

  /// Trait de la moyenne, légendé au-dessus de la plus longue suite de barres qui ne le
  /// dépassent pas.
  void _average(
    Canvas canvas,
    Size size,
    BarNotes notes,
    double mean,
    double y,
    double slot,
    List<double> heights,
    double base,
  ) {
    dashedLine(canvas, size.width, y, notes.ink);
    final text = _text(notes.average(mean), notes, notes.ink, FontWeight.w500);
    // Une barre gêne si elle, ou son chiffre, monte dans la bande de la légende.
    bool clear(int i) {
      final above = i == selected && heights[i] > 0 ? text.height : 0;
      return base - heights[i] - above >= y;
    }

    var from = 0, best = (0, 0);
    for (var i = 0; i <= heights.length; i++) {
      if (i < heights.length && clear(i)) continue;
      if (i - from > best.$2 - best.$1) best = (from, i);
      from = i + 1;
    }
    final middle = (best.$1 + best.$2) / 2 * slot;
    final x = (middle - text.width / 2).clamp(0.0, size.width - text.width);
    final at = Offset(x, y - text.height - 2);
    if ((best.$2 - best.$1) * slot < text.width) {
      canvas.drawRect(at & text.size, Paint()..color = notes.background);
    }
    text.paint(canvas, at);
  }

  @override
  bool shouldRepaint(BarsPainter old) =>
      old.selected != selected ||
      old.color != color ||
      old.emptyColor != emptyColor ||
      old.notes?.style != notes?.style ||
      old.notes?.scaler != notes?.scaler ||
      !_same(old.notes?.ticks ?? const [], notes?.ticks ?? const []) ||
      !_same(old.values, values);

  static bool _same(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
