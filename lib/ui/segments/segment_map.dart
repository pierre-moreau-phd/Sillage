/// Petite carte d'un segment : son tracé, son départ et son arrivée.
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../l10n/app_text.dart';
import '../map_tiles.dart';
import '../tokens.dart';

/// Carte fixe cadrée sur le segment : tracé (couleur tracé), départ (point creux), arrivée
/// (point plein). Sans geste : elle sert à reconnaître le lieu. [tiles] faux : fond uni.
class SegmentMap extends StatefulWidget {
  /// Crée la carte de [path] (latitude, longitude en degrés, au moins un point).
  const SegmentMap({super.key, required this.path, this.tiles = true});

  /// Tracé du segment.
  final List<(double lat, double lon)> path;

  /// Charger les tuiles OSM.
  final bool tiles;

  @override
  State<SegmentMap> createState() => _SegmentMapState();
}

class _SegmentMapState extends State<SegmentMap> {
  late final OsmTiles? _tiles = widget.tiles ? OsmTiles() : null;

  @override
  void dispose() {
    _tiles?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final line = [for (final (lat, lon) in widget.path) LatLng(lat, lon)];
    if (line.isEmpty) return ColoredBox(color: colors.line);
    return ClipRRect(
      borderRadius: BorderRadius.circular(SillageSizes.radius),
      child: FlutterMap(
        options: MapOptions(
          initialCameraFit: CameraFit.coordinates(
            coordinates: line,
            padding: const EdgeInsets.all(SillageSizes.mapFitPadding),
            maxZoom: SillageSizes.segmentMapMaxZoom,
          ),
          backgroundColor: colors.line,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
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
                point: line.first,
                radius: SillageSizes.positionDot,
                color: colors.surface,
                borderColor: colors.track,
                borderStrokeWidth: SillageSizes.positionDotBorder,
              ),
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
