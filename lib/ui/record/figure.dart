/// Une mesure affichée : libellé, valeur en chiffres tabulaires, unité.
library;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// Libellé discret au-dessus, valeur en gros, unité à côté.
class Figure extends StatelessWidget {
  /// Crée une mesure.
  const Figure({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    this.size = SillageSizes.figureMedium,
  });

  /// Libellé (« Distance »).
  final String label;

  /// Valeur mise en forme (« 1,23 »).
  final String value;

  /// Unité (« km »).
  final String unit;

  /// Corps de la valeur.
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(label, style: text.labelMedium?.copyWith(color: colors.muted)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: figureStyle.copyWith(fontSize: size, color: colors.ink),
                ),
                TextSpan(
                  text: ' $unit',
                  style: text.bodyMedium?.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
