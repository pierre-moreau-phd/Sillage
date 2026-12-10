/// Couche de carte de chaleur pour flutter_map : une case par cellule de la grille du domaine.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../domain/domain.dart';
import '../tokens.dart';

/// Cellules d'une ou plusieurs grilles (`HeatGrid`) prêtes à dessiner : coordonnées de tuile,
/// niveau d'intensité, cadre.
class HeatCells {
  HeatCells._(this.zoom, this.xs, this.ys, this.levels, this.max, this._box, this._focus);

  /// Somme de [grids] (même zoom) : un tracé n'a qu'un sport, donc la somme des grilles de
  /// chaque sport compte bien les sorties passées par chaque case, tous sports confondus.
  factory HeatCells.of(Iterable<HeatGrid> grids) {
    final merged = <int, int>{};
    var zoom = 0;
    for (final g in grids) {
      zoom = g.zoom;
      for (final MapEntry(:key, :value) in g.counts.entries) {
        merged[key] = (merged[key] ?? 0) + value;
      }
    }
    final n = merged.length, size = 1 << zoom;
    final xs = Int32List(n), ys = Int32List(n), levels = Uint8List(n);
    final top = merged.values.fold(0, math.max);
    var minX = size, minY = size, maxX = -1, maxY = -1, i = 0;
    for (final MapEntry(:key, :value) in merged.entries) {
      final x = key ~/ size, y = key % size;
      xs[i] = x;
      ys[i] = y;
      levels[i] = heatLevel(value, top);
      minX = math.min(minX, x);
      minY = math.min(minY, y);
      maxX = math.max(maxX, x);
      maxY = math.max(maxY, y);
      i++;
    }
    final box = n == 0 ? null : (minX, minY, maxX, maxY);
    return HeatCells._(zoom, xs, ys, levels, top, box, _focusBox(merged, zoom));
  }

  /// Blocs du regroupement de [focus] : 2^6 cases de côté (environ 6 km à la latitude de Paris).
  static const focusShift = 6;

  /// Cadre de la zone la plus fréquentée : les blocs non vides voisins (8 voisins) forment des
  /// zones ; celle qui cumule le plus de passages l'emporte (essai S4, M2 : sorties dans deux
  /// villes, cadre de tout illisible).
  static (int, int, int, int)? _focusBox(Map<int, int> merged, int zoom) {
    if (merged.isEmpty) return null;
    final size = 1 << zoom, shift = math.min(focusShift, zoom), blocksPerSide = size >> shift;
    int blockOf(int key) => ((key ~/ size) >> shift) * blocksPerSide + ((key % size) >> shift);
    final passes = <int, int>{};
    for (final MapEntry(:key, :value) in merged.entries) {
      passes.update(blockOf(key), (v) => v + value, ifAbsent: () => value);
    }
    final zoneOf = <int, int>{};
    var best = 0, bestPasses = -1, zone = 0;
    for (final first in passes.keys) {
      if (zoneOf.containsKey(first)) continue;
      var total = 0;
      final todo = [first];
      zoneOf[first] = zone;
      while (todo.isNotEmpty) {
        final b = todo.removeLast();
        total += passes[b]!;
        final bx = b ~/ blocksPerSide, by = b % blocksPerSide;
        for (var dx = -1; dx <= 1; dx++) {
          for (var dy = -1; dy <= 1; dy++) {
            final x = bx + dx, y = by + dy;
            if (x < 0 || y < 0 || x >= blocksPerSide || y >= blocksPerSide) continue;
            final next = x * blocksPerSide + y;
            if (passes.containsKey(next) && !zoneOf.containsKey(next)) {
              zoneOf[next] = zone;
              todo.add(next);
            }
          }
        }
      }
      if (total > bestPasses) (best, bestPasses) = (zone, total);
      zone++;
    }
    var minX = size, minY = size, maxX = -1, maxY = -1;
    for (final key in merged.keys) {
      if (zoneOf[blockOf(key)] != best) continue;
      final x = key ~/ size, y = key % size;
      minX = math.min(minX, x);
      minY = math.min(minY, y);
      maxX = math.max(maxX, x);
      maxY = math.max(maxY, y);
    }
    return (minX, minY, maxX, maxY);
  }

  /// Nombre de niveaux d'intensité.
  static const levelCount = 6;

  /// Zoom de la grille.
  final int zoom;

  /// Colonne (x) de chaque case, numérotation des tuiles OSM.
  final Int32List xs;

  /// Ligne (y) de chaque case.
  final Int32List ys;

  /// Niveau d'intensité de chaque case, de 0 à [levelCount] − 1.
  final Uint8List levels;

  /// Plus grand nombre de sorties dans une case.
  final int max;

  final (int, int, int, int)? _box, _focus;

  /// Nombre de cases.
  int get length => xs.length;

  /// Cadre de toutes les cases ; null sans case.
  LatLngBounds? get bounds => _bounds(_box);

  /// Cadre de la zone la plus fréquentée (vue de départ de la carte) ; null sans case.
  LatLngBounds? get focus => _bounds(_focus);

  LatLngBounds? _bounds((int, int, int, int)? box) => switch (box) {
    null => null,
    (final x0, final y0, final x1, final y1) => LatLngBounds(
      tileCorner(x0, y1 + 1, zoom),
      tileCorner(x1 + 1, y0, zoom),
    ),
  };

  /// Côté d'une case en mètres au centre du cadre (Web Mercator : 40 075 km × cos(latitude) /
  /// 2^zoom) ; null sans case.
  double? get cellMeters {
    final b = bounds;
    if (b == null) return null;
    return 40075016.686 * math.cos(b.center.latitude * math.pi / 180) / (1 << zoom);
  }
}

/// Niveau d'intensité d'une case vue par [count] sorties quand la plus dense en a [max] :
/// échelle logarithmique (quelques passages restent visibles à côté d'un trajet quotidien).
int heatLevel(int count, int max) {
  if (max <= 1 || count >= max) return HeatCells.levelCount - 1;
  final t = math.log(count) / math.log(max);
  return (t * (HeatCells.levelCount - 1)).round().clamp(0, HeatCells.levelCount - 1);
}

/// Opacité d'un niveau : de [SillageOpacity.heatMin] à 1.
double heatOpacity(int level) =>
    SillageOpacity.heatMin + (1 - SillageOpacity.heatMin) * level / (HeatCells.levelCount - 1);

/// Coin nord-ouest de la tuile (x, y) au niveau [zoom], en degrés.
LatLng tileCorner(int x, int y, int zoom) {
  final n = (1 << zoom).toDouble();
  final lat = math.atan(_sinh(math.pi * (1 - 2 * y / n))) * 180 / math.pi;
  return LatLng(lat, x / n * 360 - 180);
}

double _sinh(double v) => (math.exp(v) - math.exp(-v)) / 2;

/// Couche flutter_map : chaque case en carré de la couleur du tracé, plus opaque si plus de
/// sorties y passent. Seules les cases visibles sont dessinées.
class HeatLayer extends StatelessWidget {
  /// Crée la couche.
  const HeatLayer({super.key, required this.cells});

  /// Cases à dessiner.
  final HeatCells cells;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return MobileLayerTransformer(
      child: CustomPaint(
        size: Size.infinite,
        painter: HeatPainter(
          cells: cells,
          scale: heatScale(camera.zoom, cells.zoom),
          origin: camera.pixelOrigin,
          color: SillageColors.of(context).track,
        ),
      ),
    );
  }
}

/// Pixels par case au zoom de carte [mapZoom] pour une grille de niveau [gridZoom] : en Web
/// Mercator, le monde fait 256 × 2^zoom pixels, et une case de la grille 256 × 2^(zoom − gridZoom).
double heatScale(double mapZoom, int gridZoom) => 256 * math.pow(2, mapZoom - gridZoom).toDouble();

/// Dessine les cases : un chemin par niveau, rempli d'une seule couleur.
class HeatPainter extends CustomPainter {
  /// Crée le dessin ; [origin] : pixel du coin haut-gauche de la vue au zoom courant.
  const HeatPainter({
    required this.cells,
    required this.scale,
    required this.origin,
    required this.color,
  });

  /// Cases.
  final HeatCells cells;

  /// Pixels par case.
  final double scale;

  /// Origine de la vue, en pixels du monde.
  final Offset origin;

  /// Couleur des cases.
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paths = [for (var l = 0; l < HeatCells.levelCount; l++) Path()];
    final side = math.max(scale, SillageSizes.heatCellMin);
    for (var i = 0; i < cells.length; i++) {
      final left = cells.xs[i] * scale - origin.dx;
      if (left > size.width || left + side < 0) continue;
      final top = cells.ys[i] * scale - origin.dy;
      if (top > size.height || top + side < 0) continue;
      paths[cells.levels[i]].addRect(Rect.fromLTWH(left, top, side, side));
    }
    for (var l = 0; l < HeatCells.levelCount; l++) {
      canvas.drawPath(paths[l], Paint()..color = color.withValues(alpha: heatOpacity(l)));
    }
  }

  @override
  bool shouldRepaint(HeatPainter old) =>
      old.cells != cells || old.scale != scale || old.origin != origin || old.color != color;
}
