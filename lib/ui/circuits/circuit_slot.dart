/// Place du circuit sur l'écran Enregistrer : en proposer un, ou voir et retirer celui choisi.
library;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../data/circuits/followed_circuit.dart';
import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../tokens.dart';
import '../widgets/guarded.dart';
import 'circuit_screen.dart';
import 'circuit_text.dart';

/// Bouton « Proposer un circuit » (inactif sans position), ou puce du circuit suivi.
class CircuitSlot extends StatelessWidget {
  /// Crée l'emplacement ; [fix] : position actuelle, [onSport] : sport du circuit choisi.
  const CircuitSlot({
    super.key,
    required this.followed,
    required this.fix,
    required this.sport,
    required this.onSport,
    this.mapTiles = true,
  });

  /// Circuit suivi ; null : rien à montrer.
  final FollowedCircuit? followed;

  /// Position actuelle ; null pendant la recherche du GPS.
  final TrackPoint? fix;

  /// Sport choisi.
  final Sport sport;

  /// Appelé avec le sport du circuit choisi.
  final ValueChanged<Sport> onSport;

  /// Charger les tuiles de carte (faux dans les tests).
  final bool mapTiles;

  Future<void> _choose(BuildContext context) async {
    final at = fix!;
    final chosen = await Navigator.of(context).push(
      MaterialPageRoute<Circuit>(
        builder: (_) => CircuitScreen(
          start: LatLng(at.lat, at.lon),
          kind: CircuitKind.forSport(sport),
          mapTiles: mapTiles,
        ),
      ),
    );
    if (chosen == null) return;
    onSport(chosen.kind.sport);
    await followed!.follow(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final followed = this.followed;
    if (followed == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: followed,
      builder: (context, circuit, _) => circuit == null
          ? FilledButton.icon(
              onPressed: fix == null ? null : () => runGuarded(context, () => _choose(context)),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, SillageSizes.mapButton),
                // Sombre dans les deux thèmes : le fond de carte est toujours clair.
                backgroundColor: SillageColors.light.ink,
                foregroundColor: SillageColors.light.surface,
                disabledBackgroundColor: colors.surface,
                disabledForegroundColor: colors.muted,
              ),
              icon: const Icon(Icons.loop),
              label: Text(t.circuitPropose),
            )
          : InputChip(
              avatar: Icon(circuitIcon(circuit.kind), size: SillageSizes.chipIcon),
              label: Text(t.circuitChosen(circuitKm(circuit))),
              deleteButtonTooltipMessage: t.circuitRemove,
              onPressed: fix == null ? null : () => runGuarded(context, () => _choose(context)),
              onDeleted: () => runGuarded(context, () => followed.follow(null)),
            ),
    );
  }
}
