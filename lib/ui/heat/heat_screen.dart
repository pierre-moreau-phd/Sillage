import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../map_tiles.dart';
import '../progress/sport_filter.dart';
import '../services.dart';
import '../tokens.dart';
import '../widgets/empty_state.dart';
import 'heat_layer.dart';

/// Zoom de carte le plus proche : une case de la grille (niveau 18) y fait 64 pixels.
const double heatMaxZoom = 16;

/// Écrire le temps de calcul dans le journal : version de profil, ou construction avec
/// `--dart-define=SILLAGE_MESURE=true` (essais sur l'émulateur).
const heatTiming = kProfileMode || bool.fromEnvironment('SILLAGE_MESURE');

/// Zoom de carte le plus proche quand la carte se cadre sur les cases.
const double heatFitMaxZoom = 14;

/// Carte de chaleur de tous les tracés (domaine `buildHeat`), filtrable par sport.
///
/// Chaque case (environ 100 m de côté) prend la couleur du tracé, d'autant plus opaque que
/// plus de sorties l'ont traversée ; la légende donne le maximum.
class HeatScreen extends StatefulWidget {
  /// Crée l'écran ; [mapTiles] faux dans les tests.
  const HeatScreen({super.key, this.mapTiles = true});

  /// Charger les tuiles OSM.
  final bool mapTiles;

  @override
  State<HeatScreen> createState() => _HeatScreenState();
}

class _HeatScreenState extends State<HeatScreen> {
  final _map = MapController();
  late final OsmTiles? _tiles = widget.mapTiles ? OsmTiles() : null;
  final _cells = <Sport?, HeatCells>{};
  Map<Sport, HeatGrid>? _grids;
  Sport? _sport;
  bool _started = false, _mapReady = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    final clock = Stopwatch()..start();
    final grids = await SillageScope.of(context).heat.grids();
    if (!mounted) return;
    setState(() => _grids = grids);
    if (heatTiming) {
      // Mesure du critère 6 (moins de 2 s pour 1 000 activités) : de l'ouverture au premier
      // dessin des cases, dans le journal Android (`adb logcat -s flutter`).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        debugPrint('Carte de chaleur : ${clock.elapsedMilliseconds} ms, ${_current.length} cases');
      });
    }
  }

  HeatCells get _current => _cells.putIfAbsent(
    _sport,
    () => HeatCells.of(_sport == null ? _grids!.values : [?_grids![_sport]]),
  );

  void _select(Sport? sport) {
    setState(() => _sport = sport);
    final bounds = _current.bounds;
    if (_mapReady && bounds != null) _map.fitCamera(_fit(bounds));
  }

  CameraFit _fit(LatLngBounds bounds) => CameraFit.bounds(
    bounds: bounds,
    padding: const EdgeInsets.all(SillageSizes.mapFitPadding),
    maxZoom: heatFitMaxZoom,
  );

  @override
  void dispose() {
    _map.dispose();
    _tiles?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final grids = _grids;
    return Scaffold(
      appBar: AppBar(title: Text(t.heatTitle)),
      body: switch (grids) {
        null => const Center(child: CircularProgressIndicator()),
        _ when grids.isEmpty => EmptyState(
          icon: Icons.blur_on,
          title: t.heatEmptyTitle,
          body: t.heatEmptyBody,
        ),
        _ => Column(
          children: [
            SportFilter(sports: presentSports(grids.keys), selected: _sport, onChanged: _select),
            const SizedBox(height: SillageSizes.gap),
            Expanded(child: _mapOf(_current)),
          ],
        ),
      },
    );
  }

  Widget _mapOf(HeatCells cells) {
    final colors = SillageColors.of(context);
    final bounds = cells.bounds;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCameraFit: bounds == null ? null : _fit(bounds),
        minZoom: 2,
        maxZoom: heatMaxZoom,
        backgroundColor: colors.line,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onMapReady: () => _mapReady = true,
      ),
      children: [
        if (_tiles case final tiles?)
          TileLayer(
            urlTemplate: osmTileUrl,
            userAgentPackageName: osmUserAgentPackage,
            tileProvider: tiles.provider,
            maxZoom: heatMaxZoom,
          ),
        HeatLayer(cells: cells),
        Align(
          alignment: Alignment.bottomLeft,
          child: _Legend(cells: cells),
        ),
        SimpleAttributionLayer.singleLink(text: AppText.of(context).mapAttribution),
      ],
    );
  }
}

/// Légende : dégradé de 1 à la case la plus dense, et la taille des cases.
class _Legend extends StatelessWidget {
  const _Legend({required this.cells});

  final HeatCells cells;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final small = Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.ink);
    final meters = cells.cellMeters;
    return Container(
      margin: const EdgeInsets.all(SillageSizes.gap),
      padding: const EdgeInsets.all(SillageSizes.gap),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: SillageOpacity.overlay),
        borderRadius: BorderRadius.circular(SillageSizes.radius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('1', style: small),
              const SizedBox(width: SillageSizes.gap),
              Container(
                width: SillageSizes.heatLegendWidth,
                height: SillageSizes.heatLegendBar,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colors.track.withValues(alpha: heatOpacity(0)),
                      colors.track.withValues(alpha: heatOpacity(HeatCells.levelCount - 1)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: SillageSizes.gap),
              Text('${cells.max}', style: small),
            ],
          ),
          if (meters != null) Text(t.heatLegend(meters.round()), style: small),
        ],
      ),
    );
  }
}
