/// Choix du sport avant le départ : un bouton rond par sport, sur une seule ligne.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';

/// Sports côte à côte, le choisi en couleur principale.
class SportPicker extends StatelessWidget {
  /// Crée le choix ; [onChanged] null : inactif.
  const SportPicker({super.key, required this.selected, required this.onChanged});

  /// Sport choisi.
  final Sport selected;

  /// Appelé avec le sport touché.
  final ValueChanged<Sport>? onChanged;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [for (final sport in Sport.values) Expanded(child: _button(context, sport))],
  );

  Widget _button(BuildContext context, Sport sport) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final on = sport == selected;
    return Semantics(
      button: true,
      selected: on,
      child: InkResponse(
        onTap: onChanged == null ? null : () => onChanged!(sport),
        radius: SillageSizes.sportButton,
        child: Column(
          children: [
            CircleAvatar(
              radius: SillageSizes.sportButton / 2,
              backgroundColor: on ? colors.primary : colors.background,
              child: Icon(
                sportIcon(sport),
                size: SillageSizes.sportIcon,
                color: on ? colors.onPrimary : colors.ink,
              ),
            ),
            const SizedBox(height: SillageSizes.gap * 0.75),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                sport == Sport.hike ? t.sportHikeShort : sportLabel(t, sport),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: SillageSizes.unitMin,
                  color: on ? colors.ink : colors.muted,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
