/// Bouton rond et pastille de texte posés sur une carte.
library;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// Bouton rond à icône, lisible sur n'importe quelle carte.
class MapButton extends StatelessWidget {
  /// Crée le bouton.
  const MapButton({super.key, required this.icon, required this.tooltip, required this.onPressed});

  /// Retour à l'écran précédent.
  factory MapButton.back(BuildContext context) => MapButton(
    icon: Icons.arrow_back,
    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
    onPressed: () => Navigator.maybePop(context),
  );

  /// Icône.
  final IconData icon;

  /// Nom de l'action (aide au toucher long et lecteur d'écran).
  final String tooltip;

  /// Action ; null : inactif.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => MapDisc(
    child: IconButton(icon: Icon(icon), tooltip: tooltip, onPressed: onPressed),
  );
}

/// Fond rond d'un bouton posé sur une carte.
class MapDisc extends StatelessWidget {
  /// Crée le fond autour de [child].
  const MapDisc({super.key, required this.child});

  /// Bouton.
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: SillageColors.of(context).surface,
    shape: const CircleBorder(),
    elevation: 2,
    shadowColor: SillageColors.mapShadow,
    child: SizedBox.square(dimension: SillageSizes.mapButton, child: child),
  );
}

/// Pastille d'état posée sur une carte : icône, texte, action éventuelle.
class MapPill extends StatelessWidget {
  /// Crée la pastille.
  const MapPill({
    super.key,
    required this.icon,
    required this.label,
    this.active = true,
    this.action,
  });

  /// Icône.
  final IconData icon;

  /// Texte.
  final String label;

  /// Icône en couleur principale ; sinon grise.
  final bool active;

  /// Bouton à droite du texte ; null : aucun.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    return Material(
      color: colors.surface,
      shape: const StadiumBorder(),
      elevation: 2,
      shadowColor: SillageColors.mapShadow,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: SillageSizes.mapButton),
        child: Padding(
          padding: EdgeInsets.only(
            left: SillageSizes.gap * 1.5,
            right: action == null ? SillageSizes.page : SillageSizes.gap / 2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: SillageSizes.blockTitle,
                color: active ? colors.primary : colors.muted,
              ),
              const SizedBox(width: SillageSizes.gap),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: colors.ink, fontWeight: FontWeight.w500),
                ),
              ),
              ?action,
            ],
          ),
        ),
      ),
    );
  }
}
