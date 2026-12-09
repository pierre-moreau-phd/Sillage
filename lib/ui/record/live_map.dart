/// Mini-carte de l'enregistrement : tracé, position actuelle, attribution OpenStreetMap.
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../map_tiles.dart';
import '../tokens.dart';

/// Carte qui suit la position : le tracé (couleur tracé des tokens) et le dernier point.
///
/// Sans interaction (pas de geste parasite en courant). [tiles] faux : fond uni (tests).
class LiveMap extends StatefulWidget {
  /// Crée la carte.
  const LiveMap({super.key, required this.points, this.tiles = true});

  /// Points gardés de la sortie.
  final List<TrackPoint> points;

  /// Charger les tuiles OSM.
  final bool tiles;

  @override
  State<LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<LiveMap> {
  final _controller = MapController();
  late final OsmTiles? _tiles = widget.tiles ? OsmTiles() : null;
  bool _ready = false;

  @override
  void didUpdateWidget(LiveMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final last = widget.points.lastOrNull;
    if (_ready && last != null) {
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
    final last = widget.points.lastOrNull;
    if (last == null) return ColoredBox(color: colors.line);
    final line = [for (final p in widget.points) LatLng(p.lat, p.lon)];
    return ClipRRect(
      borderRadius: BorderRadius.circular(SillageSizes.radius),
      child: FlutterMap(
        mapController: _controller,
        options: MapOptions(
          initialCenter: LatLng(last.lat, last.lon),
          initialZoom: SillageSizes.liveMapZoom,
          backgroundColor: colors.line,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
          onMapReady: () => _ready = true,
        ),
        children: [
          if (_tiles case final tiles?)
            TileLayer(
              urlTemplate: osmTileUrl,
              userAgentPackageName: osmUserAgentPackage,
              tileProvider: tiles.provider,
            ),
          PolylineLayer(
            polylines: [
              Polyline(points: line, color: colors.track, strokeWidth: SillageSizes.trackWidth),
            ],
          ),
          CircleLayer(
            circles: [
              CircleMarker(
                point: line.last,
                radius: SillageSizes.positionDot,
                color: colors.track,
                borderColor: colors.surface,
                borderStrokeWidth: SillageSizes.positionDotBorder,
              ),
            ],
          ),
          SimpleAttributionLayer.singleLink(text: AppText.of(context).mapAttribution),
        ],
      ),
    );
  }
}
