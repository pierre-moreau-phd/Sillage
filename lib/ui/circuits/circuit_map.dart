/// Carte des circuits proposés : celui choisi en couleur, les autres en gris.
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/domain.dart';
import '../map_tiles.dart';
import '../tokens.dart';
import 'circuit_text.dart';

/// Carte qu'on peut déplacer et zoomer, recadrée sur le circuit [selected] quand il change.
class CircuitMap extends StatefulWidget {
  /// Crée la carte.
  const CircuitMap({
    super.key,
    required this.start,
    required this.circuits,
    required this.selected,
    this.padding = EdgeInsets.zero,
    this.tiles = true,
  });

  /// Départ.
  final LatLng start;

  /// Circuits proposés.
  final List<Circuit> circuits;

  /// Rang du circuit choisi.
  final int selected;

  /// Bords de la carte couverts par des boutons ou un panneau : le circuit se cadre entre eux.
  final EdgeInsets padding;

  /// Charger les tuiles OSM (faux dans les tests).
  final bool tiles;

  @override
  State<CircuitMap> createState() => _CircuitMapState();
}

class _CircuitMapState extends State<CircuitMap> {
  final _controller = MapController();
  late final OsmTiles? _tiles = widget.tiles ? OsmTiles() : null;
  late List<List<LatLng>> _lines = widget.circuits.map(circuitLine).toList();
  bool _ready = false;
  Size? _size;

  @override
  void didUpdateWidget(CircuitMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.circuits.elementAtOrNull(oldWidget.selected);
    final now = widget.circuits.elementAtOrNull(widget.selected);
    if (!identical(oldWidget.circuits, widget.circuits)) {
      _lines = widget.circuits.map(circuitLine).toList();
    }
    if (!identical(before, now)) _fit();
  }

  /// Recadre quand la place change : les fiches des propositions agrandissent le panneau.
  void _onSize(Size size) {
    if (size == _size) return;
    _size = size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fit();
    });
  }

  void _fit() {
    final line = _lines.elementAtOrNull(widget.selected);
    if (!_ready || line == null) return;
    _controller.fitCamera(
      CameraFit.coordinates(
        coordinates: line,
        padding: widget.padding + const EdgeInsets.all(SillageSizes.gapLarge),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _tiles?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final chosen = _lines.elementAtOrNull(widget.selected);
    return LayoutBuilder(
      builder: (context, constraints) {
        _onSize(constraints.biggest);
        return _map(colors, chosen);
      },
    );
  }

  Widget _map(SillageColors colors, List<LatLng>? chosen) {
    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: widget.start,
        initialZoom: SillageSizes.circuitMapZoom,
        backgroundColor: colors.line,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onMapReady: () {
          _ready = true;
          _fit();
        },
      ),
      children: [
        if (_tiles case final tiles?) OsmLayer(tiles: tiles),
        PolylineLayer(
          polylines: [
            for (final line in _lines)
              if (!identical(line, chosen))
                Polyline(
                  points: line,
                  color: SillageColors.light.muted,
                  strokeWidth: SillageSizes.chartLine,
                ),
            if (chosen != null)
              Polyline(
                points: chosen,
                color: SillageColors.circuit,
                strokeWidth: SillageSizes.speedTrack,
                borderColor: SillageColors.light.surface,
                borderStrokeWidth: SillageSizes.positionDotBorder,
              ),
          ],
        ),
        CircleLayer(
          circles: [
            CircleMarker(
              point: widget.start,
              radius: SillageSizes.positionDot,
              color: SillageColors.light.ink,
              borderColor: SillageColors.light.surface,
              borderStrokeWidth: SillageSizes.positionDotBorder,
            ),
          ],
        ),
        OsmCredit(bottom: widget.padding.bottom),
      ],
    );
  }
}
