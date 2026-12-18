/// Écran en deux parts : une carte pleine largeur, un panneau arrondi qui la recouvre un peu.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';

/// Carte en haut, panneau en bas à sa hauteur naturelle ; la carte prend le reste, et l'écran
/// défile si ce reste est trop petit (grands caractères, petit écran, mode paysage). Il s'ouvre
/// alors calé sur le bas du panneau : les boutons se voient d'emblée, la carte est au-dessus.
class MapSheet extends StatelessWidget {
  /// Crée l'écran.
  const MapSheet({
    super.key,
    required this.map,
    required this.sheet,
    this.top,
    this.bottom,
    this.color,
  });

  /// Hauteur de carte couverte par le haut arrondi du panneau.
  static const double overlap = SillageSizes.sheetRadius;

  /// Carte.
  final Widget map;

  /// Contenu du panneau.
  final Widget sheet;

  /// Boutons en haut de la carte, sous la barre système.
  final Widget? top;

  /// Bouton en bas à gauche de la carte, au-dessus du panneau.
  final Widget? bottom;

  /// Couleur du panneau ; celle des surfaces par défaut.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fill = color ?? SillageColors.of(context).surface;
    const margin = SillageSizes.page;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overMapStyle,
      // Même couleur que le panneau : il est remonté sur la carte, et laisse sa place en bas.
      child: ColoredBox(
        color: fill,
        child: CustomScrollView(
          reverse: true, // départ calé en bas
          physics: const ClampingScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                children: [
                  Expanded(
                    // Hauteur annoncée (une carte n'en a pas d'elle-même) : minimum avant de défiler.
                    child: SizedBox(
                      height: SillageSizes.sheetMapMin,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          map,
                          if (top case final top?)
                            Positioned(
                              left: margin,
                              right: margin,
                              top: MediaQuery.paddingOf(context).top + SillageSizes.gap,
                              child: top,
                            ),
                          if (bottom case final bottom?)
                            Positioned(
                              left: margin,
                              bottom: overlap + SillageSizes.gap * 1.5,
                              child: bottom,
                            ),
                        ],
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -overlap),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(overlap)),
                      ),
                      child: SizedBox(width: double.infinity, child: sheet),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
