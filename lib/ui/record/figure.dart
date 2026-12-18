/// Une mesure affichée : libellé, valeur, unité.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// Valeur en gros, unité plus petite et grise à côté ; rétrécit si la place manque.
class ValueText extends StatelessWidget {
  /// Crée la valeur ; [tabular] : chiffres de même largeur (une valeur qui change).
  const ValueText({
    super.key,
    required this.value,
    this.unit = '',
    required this.size,
    this.tabular = false,
    this.alignment = Alignment.centerLeft,
  });

  /// Valeur mise en forme (« 1,23 »).
  final String value;

  /// Unité (« km ») ; vide : aucune.
  final String unit;

  /// Corps de la valeur.
  final double size;

  /// Chiffres de même largeur.
  final bool tabular;

  /// Côté où la valeur reste calée quand elle rétrécit.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final style = displayStyle(size, colors.ink);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text.rich(
        TextSpan(
          text: value,
          style: tabular ? style.copyWith(fontFeatures: figureStyle.fontFeatures) : style,
          children: [
            if (unit.isNotEmpty)
              TextSpan(
                text: ' $unit',
                style: TextStyle(
                  fontSize: math.max(SillageSizes.unitMin, size * SillageSizes.unitShare),
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                  color: colors.muted,
                ),
              ),
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

/// Libellé discret au-dessus, valeur en gros, unité à côté.
class Figure extends StatelessWidget {
  /// Crée une mesure.
  const Figure({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    this.size = SillageSizes.figureMedium,
    this.tabular = false,
  });

  /// Libellé (« Distance »).
  final String label;

  /// Valeur mise en forme (« 1,23 »).
  final String value;

  /// Unité (« km »).
  final String unit;

  /// Corps de la valeur.
  final double size;

  /// Chiffres de même largeur (valeur qui change sous les yeux).
  final bool tabular;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: SillageColors.of(context).muted),
      ),
      const SizedBox(height: SillageSizes.gap * 0.75),
      ValueText(value: value, unit: unit, size: size, tabular: tabular),
    ],
  );
}
