/// Carte d'un tracé terminé : cadrée sur le tracé, début et fin marqués, portion surlignée.
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../map_tiles.dart';
import '../tokens.dart';
import 'speed_track.dart';

/// Tracé en couleur de tracé des tokens, sur fond OSM ; carte fixe (pas de geste : elle vit
/// dans une page qui défile).
///
/// [highlight] (indices inclus) : la portion choisie reste en couleur de tracé, le reste passe
/// en gris, et les marques suivent la portion. [levels] (une valeur par point) : tracé coloré
/// du plus lent au plus rapide ([speedLines]), sans portion choisie. [tiles] faux : fond uni (tests, hors réseau).
class TrackMap extends StatefulWidget {
  /// Crée la carte.
  const TrackMap({super.key, required this.points, this.highlight, this.levels, this.tiles = true});

  /// Points du tracé (jamais vide).
  final List<TrackPoint> points;

  /// Portion à surligner, indices de début et de fin inclus.
  final (int, int)? highlight;

  /// Vitesse relative de chaque point (`ActivityInsights.levels`) ; null : tracé uni.
  final List<double?>? levels;

  /// Charger les tuiles OSM.
  final bool tiles;

  @override
  State<TrackMap> createState() => _TrackMapState();
}

class _TrackMapState extends State<TrackMap> {
  late final OsmTiles? _tiles = widget.tiles ? OsmTiles() : null;
  late List<LatLng> _line = _toLine(widget.points);

  static List<LatLng> _toLine(List<TrackPoint> points) => [
    for (final p in points) LatLng(p.lat, p.lon),
  ];

  @override
  void didUpdateWidget(TrackMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.points, widget.points)) _line = _toLine(widget.points);
  }

  @override
  void dispose() {
    _tiles?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final range = widget.highlight;
    final part = range == null ? _line : _line.sublist(range.$1, range.$2 + 1);
    return ClipRRect(
      borderRadius: BorderRadius.circular(SillageSizes.radius),
      child: FlutterMap(
        options: MapOptions(
          initialCameraFit: CameraFit.coordinates(
            coordinates: _line,
            padding: const EdgeInsets.all(SillageSizes.gapLarge),
            maxZoom: SillageSizes.liveMapZoom + 1,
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
              if (range != null)
                Polyline(points: _line, color: colors.muted, strokeWidth: SillageSizes.trackWidth),
              if (widget.levels case final levels? when range == null)
                ...speedLines(_line, levels, stopped: colors.muted)
              else
                Polyline(points: part, color: colors.track, strokeWidth: SillageSizes.trackWidth),
            ],
          ),
          CircleLayer(
            circles: [
              _dot(part.first, colors.primary, colors.surface),
              _dot(part.last, colors.ink, colors.surface),
            ],
          ),
          SimpleAttributionLayer.singleLink(text: AppText.of(context).mapAttribution),
        ],
      ),
    );
  }

  static CircleMarker _dot(LatLng at, Color color, Color border) => CircleMarker(
    point: at,
    radius: SillageSizes.endpointDot,
    color: color,
    borderColor: border,
    borderStrokeWidth: SillageSizes.positionDotBorder,
  );
}
