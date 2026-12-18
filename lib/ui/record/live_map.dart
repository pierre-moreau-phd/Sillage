/// Carte de l'enregistrement : position avant le départ, puis tracé parcouru.
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/domain.dart';
import '../circuits/circuit_text.dart';
import '../map_tiles.dart';
import '../tokens.dart';
import '../widgets/map_sheet.dart';

/// Carte qui suit la position. Avant le départ ([points] vide) : le point [fix] et un disque du
/// rayon de sa précision. Pendant la sortie : le tracé (couleur tracé des tokens) et son dernier
/// point. Sans position : fond uni.
///
/// Sans interaction (pas de geste parasite en courant). [tiles] faux : fond uni (tests).
class LiveMap extends StatefulWidget {
  /// Crée la carte.
  const LiveMap({super.key, required this.points, this.fix, this.circuit, this.tiles = true});

  /// Points gardés de la sortie.
  final List<TrackPoint> points;

  /// Position avant le départ ; null pendant la recherche.
  final TrackPoint? fix;

  /// Circuit à suivre, dessiné sous le tracé ; null : aucun.
  final Circuit? circuit;

  /// Charger les tuiles OSM.
  final bool tiles;

  @override
  State<LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<LiveMap> {
  final _controller = MapController();
  late final OsmTiles? _tiles = widget.tiles ? OsmTiles() : null;
  late List<LatLng>? _route = _toRoute();
  bool _ready = false;

  /// Où est la carte : dernier point de la sortie, sinon position de l'aperçu.
  TrackPoint? get _at => widget.points.lastOrNull ?? widget.fix;

  List<LatLng>? _toRoute() => switch (widget.circuit) {
    final circuit? => circuitLine(circuit),
    null => null,
  };

  @override
  void didUpdateWidget(LiveMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.circuit, widget.circuit)) _route = _toRoute();
    final last = _at;
    if (last == null) {
      _ready = false; // carte retirée : elle se recrée centrée à la prochaine position
    } else if (_ready) {
      _controller.move(LatLng(last.lat, last.lon), _controller.camera.zoom);
    }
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
    final last = _at;
    if (last == null) return ColoredBox(color: colors.line);
    final here = LatLng(last.lat, last.lon);
    final before = widget.points.isEmpty;
    final line = [for (final p in widget.points) LatLng(p.lat, p.lon)];
    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: here,
        initialZoom: SillageSizes.liveMapZoom,
        backgroundColor: colors.line,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
        onMapReady: () => _ready = true,
      ),
      children: [
        if (_tiles case final tiles?) OsmLayer(tiles: tiles),
        PolylineLayer(
          polylines: [
            if (_route case final route?)
              Polyline(
                points: route,
                color: SillageColors.circuit,
                strokeWidth: SillageSizes.circuitWidth,
              ),
            if (line.isNotEmpty)
              Polyline(
                points: line,
                color: SillageColors.light.track,
                strokeWidth: SillageSizes.speedTrack,
                borderColor: SillageColors.light.surface,
                borderStrokeWidth: SillageSizes.positionDotBorder,
              ),
          ],
        ),
        CircleLayer(
          circles: [
            if (before)
              if (last.accuracy case final accuracy?)
                CircleMarker(
                  point: here,
                  radius: accuracy,
                  useRadiusInMeter: true,
                  color: SillageColors.circuit.withValues(alpha: SillageOpacity.accuracy),
                ),
            CircleMarker(
              point: here,
              radius: SillageSizes.positionDot,
              color: before ? SillageColors.circuit : SillageColors.light.track,
              borderColor: SillageColors.light.surface,
              borderStrokeWidth: SillageSizes.positionDotBorder,
            ),
          ],
        ),
        const OsmCredit(bottom: MapSheet.overlap),
      ],
    );
  }
}
