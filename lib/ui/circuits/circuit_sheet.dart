/// Panneau de l'écran des circuits : la demande (distance, type) et les boucles proposées.
library;

import 'package:flutter/material.dart';

import '../../data/circuits/circuit_finder.dart';
import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../tokens.dart';
import 'circuit_text.dart';

/// La demande : distance sur la ligne du titre, puis types sur une ligne qui défile.
class CircuitRequest extends StatelessWidget {
  /// Crée la demande.
  const CircuitRequest({
    super.key,
    required this.kind,
    required this.km,
    required this.onKind,
    required this.onKm,
  });

  /// Type choisi.
  final CircuitKind kind;

  /// Distance choisie.
  final int km;

  /// Appelé avec le type touché.
  final ValueChanged<CircuitKind> onKind;

  /// Appelé avec la nouvelle distance.
  final ValueChanged<int> onKm;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final step = kind.sport == Sport.ride ? 5 : 1;
    final title = displayStyle(SillageSizes.figureRow, colors.ink);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
          child: Row(
            children: [
              Text(t.circuitsTitle, style: title),
              Expanded(
                child: Slider(
                  value: km.toDouble(),
                  min: kind.minKm.toDouble(),
                  max: kind.maxKm.toDouble(),
                  divisions: (kind.maxKm - kind.minKm) ~/ step,
                  inactiveColor: colors.line,
                  label: t.circuitDistance(km),
                  onChanged: (v) {
                    if (v.round() != km) onKm(v.round());
                  },
                ),
              ),
              Text(t.circuitDistance(km), style: title),
            ],
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
            child: Row(
              spacing: SillageSizes.gap,
              children: [
                for (final k in CircuitKind.values)
                  ChoiceChip(
                    avatar: Icon(circuitIcon(k)),
                    label: Text(t.circuitKind(k.name)),
                    selected: k == kind,
                    showCheckmark: false,
                    onSelected: (_) => onKind(k),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Les propositions côte à côte, avec leurs chiffres ; place gardée pour celles qui arrivent.
class CircuitCards extends StatelessWidget {
  /// Crée les fiches ; [searching] : d'autres boucles peuvent encore arriver.
  const CircuitCards({
    super.key,
    required this.circuits,
    required this.selected,
    required this.searching,
    required this.onSelect,
  });

  /// Boucles proposées.
  final List<Circuit> circuits;

  /// Rang de la boucle choisie.
  final int selected;

  /// Recherche en cours.
  final bool searching;

  /// Appelé avec le rang de la fiche touchée.
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final count = searching ? CircuitFinder.proposals : circuits.length;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SillageSizes.gap,
        children: [
          for (var i = 0; i < count; i++)
            Expanded(
              child: _CircuitCard(
                circuit: circuits.elementAtOrNull(i),
                chosen: i == selected,
                onTap: i < circuits.length ? () => onSelect(i) : null,
              ),
            ),
        ],
      ),
    );
  }
}

/// Une boucle : distance, dénivelé, part de chemins (les inconnus sont omis).
class _CircuitCard extends StatelessWidget {
  const _CircuitCard({required this.circuit, required this.chosen, required this.onTap});

  final Circuit? circuit;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final small = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: SillageSizes.unitMin, color: colors.muted);
    return Semantics(
      button: onTap != null,
      selected: chosen,
      child: Material(
        color: chosen ? colors.primarySoft : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SillageSizes.radius),
          side: BorderSide(
            color: chosen ? colors.primary : colors.line,
            width: SillageSizes.chartLine,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(SillageSizes.gap * 1.25),
            child: switch (circuit) {
              final c? => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: SillageSizes.gap / 2,
                children: [
                  ValueText(value: circuitKm(c), unit: t.unitKm, size: SillageSizes.figureRow),
                  if (c.gain != null) Text(t.circuitGain(formatMeters(c.gain)), style: small),
                  if (c.paths case final paths?)
                    Text(t.circuitPathsShort((paths * 100).round()), style: small),
                ],
              ),
              null => null,
            },
          ),
        ),
      ),
    );
  }
}
