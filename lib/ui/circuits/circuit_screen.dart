/// Écran des circuits : type, distance, trois boucles proposées au départ de la position.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../data/circuits/circuit_finder.dart';
import '../../domain/domain.dart';
import '../error_text.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../tokens.dart';
import '../widgets/guarded.dart';
import 'circuit_map.dart';
import 'circuit_text.dart';

/// Propose des circuits ; se ferme en rendant celui choisi (`Navigator.pop`).
class CircuitScreen extends StatefulWidget {
  /// Crée l'écran ; [start] : départ des boucles, [kind] : type proposé d'abord.
  const CircuitScreen({super.key, required this.start, required this.kind, this.mapTiles = true});

  /// Départ des boucles.
  final LatLng start;

  /// Type proposé d'abord.
  final CircuitKind kind;

  /// Charger les tuiles de carte (faux dans les tests).
  final bool mapTiles;

  @override
  State<CircuitScreen> createState() => _CircuitScreenState();
}

class _CircuitScreenState extends State<CircuitScreen> {
  late CircuitKind _kind = widget.kind;
  late int _km = _kind.usualKm;
  List<Circuit> _found = const [];
  int _selected = 0, _turn = 0;
  StreamSubscription<Circuit>? _search;
  Object? _error;

  @override
  void dispose() {
    unawaited(_search?.cancel());
    super.dispose();
  }

  /// Change la demande : les propositions d'avant ne lui répondent plus.
  void _change(VoidCallback change) {
    unawaited(_search?.cancel());
    setState(() {
      change();
      _search = null;
      _error = null;
      _found = const [];
      _turn = 0;
    });
  }

  void _find(CircuitFinder finder) {
    setState(() {
      _error = null;
      _found = const [];
      _selected = 0;
      _search = finder
          .propose(
            lat: widget.start.latitude,
            lon: widget.start.longitude,
            kind: _kind,
            meters: _km * 1000,
            turn: _turn++,
          )
          .listen(
            (c) => setState(() => _found = [..._found, c]),
            onError: (Object e) => setState(() => _error = e),
            onDone: () => setState(() => _search = null),
            cancelOnError: false,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final services = SillageScope.of(context);
    final searching = _search != null;
    final chosen = _found.elementAtOrNull(_selected);
    final map = CircuitMap(
      start: widget.start,
      circuits: _found,
      selected: _selected,
      tiles: widget.mapTiles,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(t.circuitsTitle),
        actions: [
          if (chosen != null)
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: t.circuitShare,
              onPressed: () => runGuarded(context, () => shareCircuit(t, services.files, chosen)),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            // Place pour tout voir d'un coup : la carte prend le reste. Sinon la page défile.
            final fits =
                box.maxHeight >= MediaQuery.textScalerOf(context).scale(SillageSizes.circuitPage);
            final children = [
              _Request(
                kind: _kind,
                km: _km,
                onKind: (kind) => _change(() {
                  _kind = kind;
                  _km = kind.usualKm;
                }),
                onKm: (km) => _change(() => _km = km),
              ),
              if (fits)
                Expanded(child: map)
              else
                SizedBox(height: SillageSizes.detailMap, child: map),
              const SizedBox(height: SillageSizes.gap),
              if (chosen != null)
                _Proposals(
                  circuits: _found,
                  selected: _selected,
                  onSelect: (i) => setState(() => _selected = i),
                )
              else
                Text(
                  switch (_error) {
                    final error? => t.circuitFailed(errorText(t, error)),
                    _ when searching => t.circuitSearching,
                    _ => t.circuitNote,
                  },
                  style: text.bodyMedium?.copyWith(
                    color: _error == null ? colors.muted : colors.alert,
                  ),
                ),
              const SizedBox(height: SillageSizes.gap),
              // Place gardée : la carte ne saute pas pendant la recherche.
              SizedBox(
                height: SillageSizes.buttonProgress,
                child: searching ? const LinearProgressIndicator() : null,
              ),
              const SizedBox(height: SillageSizes.gap),
              if (chosen != null)
                FilledButton(
                  onPressed: () => Navigator.pop(context, chosen),
                  child: Text(t.circuitFollow),
                ),
              if (chosen == null)
                FilledButton(
                  onPressed: searching ? null : () => _find(services.circuits),
                  child: Text(t.circuitSearch),
                )
              else
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  children: [
                    TextButton(
                      onPressed: () => sendToWatch(context, services.files, chosen),
                      child: Text(t.circuitToWatch),
                    ),
                    TextButton(
                      onPressed: searching ? null : () => _find(services.circuits),
                      child: Text(t.circuitMore),
                    ),
                  ],
                ),
            ];
            const padding = EdgeInsets.fromLTRB(
              SillageSizes.page,
              0,
              SillageSizes.page,
              SillageSizes.page,
            );
            return fits
                ? Padding(
                    padding: padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  )
                : ListView(padding: padding, children: children);
          },
        ),
      ),
    );
  }
}

/// La demande : type et distance.
class _Request extends StatelessWidget {
  const _Request({required this.kind, required this.km, required this.onKind, required this.onKm});

  final CircuitKind kind;
  final int km;
  final ValueChanged<CircuitKind> onKind;
  final ValueChanged<int> onKm;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final step = kind.sport == Sport.ride ? 5 : 1;
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: SillageSizes.gap,
          children: [
            for (final k in CircuitKind.values)
              ChoiceChip(
                avatar: Icon(circuitIcon(k), size: SillageSizes.chipIcon),
                label: Text(t.circuitKind(k.name)),
                selected: k == kind,
                showCheckmark: false,
                onSelected: (_) => onKind(k),
              ),
          ],
        ),
        Row(
          children: [
            Text(
              t.circuitDistance(km),
              style: figureStyle.copyWith(
                fontSize: SillageSizes.figureSmall,
                color: SillageColors.of(context).ink,
              ),
            ),
            Expanded(
              child: Slider(
                value: km.toDouble(),
                min: kind.minKm.toDouble(),
                max: kind.maxKm.toDouble(),
                divisions: (kind.maxKm - kind.minKm) ~/ step,
                label: t.circuitDistance(km),
                onChanged: (v) {
                  if (v.round() != km) onKm(v.round());
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Les propositions : une puce par boucle, et les chiffres de celle choisie.
class _Proposals extends StatelessWidget {
  const _Proposals({required this.circuits, required this.selected, required this.onSelect});

  final List<Circuit> circuits;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Wrap(
          spacing: SillageSizes.gap,
          children: [
            for (final (i, c) in circuits.indexed)
              ChoiceChip(
                label: Text(t.circuitOption(circuitKm(c))),
                selected: i == selected,
                showCheckmark: false,
                onSelected: (_) => onSelect(i),
              ),
          ],
        ),
        Text(
          circuitFigures(t, circuits[selected]),
          textAlign: TextAlign.center,
          style: text.bodyLarge?.copyWith(color: colors.ink),
        ),
        Text(
          t.circuitSource,
          textAlign: TextAlign.center,
          style: text.bodySmall?.copyWith(color: colors.muted),
        ),
      ],
    );
  }
}
