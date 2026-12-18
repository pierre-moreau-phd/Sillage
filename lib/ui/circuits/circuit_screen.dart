/// Écran des circuits : carte, puis type, distance et boucles au départ de la position.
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
import '../widgets/map_button.dart';
import '../widgets/map_sheet.dart';
import 'circuit_map.dart';
import 'circuit_sheet.dart';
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
    final services = SillageScope.of(context);
    final chosen = _found.elementAtOrNull(_selected);
    return Scaffold(
      body: MapSheet(
        color: colors.background,
        map: CircuitMap(
          start: widget.start,
          circuits: _found,
          selected: _selected,
          padding: EdgeInsets.only(
            top: MediaQuery.paddingOf(context).top + SillageSizes.mapButton,
            bottom: MapSheet.overlap,
          ),
          tiles: widget.mapTiles,
        ),
        top: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            MapButton.back(context),
            if (chosen != null)
              MapButton(
                icon: Icons.share_outlined,
                tooltip: t.circuitShare,
                onPressed: () => runGuarded(context, () => shareCircuit(t, services.files, chosen)),
              ),
          ],
        ),
        sheet: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: SillageSizes.gap),
              CircuitRequest(
                kind: _kind,
                km: _km,
                onKind: (kind) => _change(() {
                  _kind = kind;
                  _km = kind.usualKm;
                }),
                onKm: (km) => _change(() => _km = km),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(SillageSizes.page, 0, SillageSizes.page, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Place gardée : la carte ne saute pas pendant la recherche.
                    Container(
                      height: SillageSizes.buttonProgress,
                      margin: const EdgeInsets.symmetric(vertical: SillageSizes.gap),
                      child: _search == null ? null : const LinearProgressIndicator(),
                    ),
                    ..._answer(t, colors, chosen, services),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Sous la demande : explication ou état de la recherche et bouton, puis les propositions.
  List<Widget> _answer(AppText t, SillageColors colors, Circuit? chosen, AppServices services) {
    final text = Theme.of(context).textTheme;
    final searching = _search != null;
    Widget main(String label, VoidCallback? onPressed) => FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(SillageSizes.mainButton),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
    if (chosen == null) {
      final error = _error;
      return [
        Text(
          error != null
              ? t.circuitFailed(errorText(t, error))
              : searching
              ? t.circuitSearching
              : t.circuitNote,
          style: text.bodyMedium?.copyWith(color: error == null ? colors.muted : colors.alert),
        ),
        const SizedBox(height: SillageSizes.page),
        main(t.circuitSearch, searching ? null : () => _find(services.circuits)),
      ];
    }
    final repeated = (chosen.repeated * 100).round();
    return [
      CircuitCards(
        circuits: _found,
        selected: _selected,
        searching: searching,
        onSelect: (i) => setState(() => _selected = i),
      ),
      const SizedBox(height: SillageSizes.gap),
      Text(
        [if (repeated > 0) '${t.circuitRepeated(repeated)}.', t.circuitSource].join(' '),
        textAlign: TextAlign.center,
        style: text.bodySmall?.copyWith(color: colors.muted),
      ),
      const SizedBox(height: SillageSizes.gap),
      main(t.circuitFollow, () => Navigator.pop(context, chosen)),
      Wrap(
        alignment: WrapAlignment.spaceEvenly,
        children: [
          TextButton.icon(
            onPressed: () => sendToWatch(context, services.files, chosen),
            icon: const Icon(Icons.watch_outlined),
            label: Text(t.circuitToWatch),
          ),
          TextButton.icon(
            onPressed: searching ? null : () => _find(services.circuits),
            icon: const Icon(Icons.loop),
            label: Text(t.circuitMore),
          ),
        ],
      ),
    ];
  }
}
