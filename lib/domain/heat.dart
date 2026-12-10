/// Carte de chaleur de tous les tracés.
library;

import 'dart:math' as math;

import 'equality.dart';

/// Grille Web Mercator : une cellule = une tuile (x, y) au niveau [zoom], numérotée comme les
/// tuiles OSM (x vers l'est, y vers le sud, de 0 à 2^zoom − 1).
class HeatGrid {
  /// Crée une grille ; [zoom] de 0 à 24.
  const HeatGrid({required this.zoom, required this.counts});

  /// Niveau de zoom de la grille (16 par défaut : environ 400 m de côté à Paris).
  final int zoom;

  /// Clé de cellule ([keyOf]) → nombre de tracés qui la traversent. Les cellules vides n'y
  /// figurent pas.
  final Map<int, int> counts;

  /// Plus grand nombre de tracés dans une cellule ; 0 si la grille est vide.
  int get max => counts.values.fold(0, math.max);

  /// Clé de la cellule (x, y) au niveau [zoom] : `x * 2^zoom + y`.
  static int keyOf(int x, int y, int zoom) => x * (1 << zoom) + y;

  /// Cellule (x, y) d'une clé de cette grille.
  (int x, int y) cellOf(int key) => (key ~/ (1 << zoom), key % (1 << zoom));

  @override
  bool operator ==(Object other) =>
      other is HeatGrid && other.zoom == zoom && sameEntries(other.counts, counts);

  @override
  int get hashCode => Object.hash(zoom, hashEntries(counts));
}

/// Construit la grille de chaleur de [tracks] (chaque tracé : (latitude, longitude) en degrés).
///
/// Un tracé compte une fois par cellule, même s'il y passe plusieurs fois. Les cellules
/// traversées entre deux points consécutifs comptent aussi (tracé continu).
///
/// Méthode (S1) : projection Web Mercator (latitude bornée à ±85,0511°), puis parcours des
/// cellules traversées par chaque segment du tracé (Amanatides et Woo) ; les points aux
/// coordonnées non finies sont ignorés. Coût linéaire en nombre de points et de cellules.
/// Lève `RangeError` si [zoom] n'est pas entre 0 et 24.
HeatGrid buildHeat(Iterable<List<(double lat, double lon)>> tracks, {int zoom = 16}) {
  RangeError.checkValueInInterval(zoom, 0, 24, 'zoom');
  final builder = _HeatBuilder(1 << zoom);
  for (final track in tracks) {
    builder.addTrack(track);
  }
  return HeatGrid(zoom: zoom, counts: builder.counts);
}

/// Latitude maximale de la projection Web Mercator, en degrés.
const double _maxLat = 85.0511287798;

class _HeatBuilder {
  _HeatBuilder(this.size);

  final int size;
  final Map<int, int> counts = {};
  final Set<int> _seen = {};

  void addTrack(List<(double, double)> track) {
    _seen.clear();
    var started = false;
    var px = 0.0, py = 0.0;
    for (final (lat, lon) in track) {
      if (!lat.isFinite || !lon.isFinite) continue;
      final x = (lon.clamp(-180.0, 180.0) + 180) / 360 * size;
      final phi = lat.clamp(-_maxLat, _maxLat) * math.pi / 180;
      final y = (1 - math.log(math.tan(phi) + 1 / math.cos(phi)) / math.pi) / 2 * size;
      // Passage de l'antiméridien (plus d'un demi-globe en x) : pas de trait qui ferait le tour
      // du monde, on repart du nouveau point (relecture S4 3.7).
      if (started && (x - px).abs() <= size / 2) {
        _walk(px, py, x, y);
      } else {
        _seen.add(_cell(x) * size + _cell(y));
        started = true;
      }
      px = x;
      py = y;
    }
    for (final key in _seen) {
      counts[key] = (counts[key] ?? 0) + 1;
    }
  }

  int _cell(double v) {
    final c = v.floor();
    return c < 0 ? 0 : (c >= size ? size - 1 : c);
  }

  /// Marque les cellules traversées de (x0, y0) à (x1, y1) ; celle de départ l'est déjà.
  void _walk(double x0, double y0, double x1, double y1) {
    var cx = _cell(x0), cy = _cell(y0);
    final ex = _cell(x1), ey = _cell(y1);
    if (cx == ex && cy == ey) return;
    final dx = x1 - x0, dy = y1 - y0;
    final stepX = dx > 0 ? 1 : -1, stepY = dy > 0 ? 1 : -1;
    final tdx = dx == 0 ? double.infinity : 1 / dx.abs();
    final tdy = dy == 0 ? double.infinity : 1 / dy.abs();
    var tx = dx == 0 ? double.infinity : (dx > 0 ? cx + 1 - x0 : x0 - cx) * tdx;
    var ty = dy == 0 ? double.infinity : (dy > 0 ? cy + 1 - y0 : y0 - cy) * tdy;
    while (cx != ex || cy != ey) {
      if (cy == ey || (cx != ex && tx < ty)) {
        cx += stepX;
        tx += tdx;
      } else {
        cy += stepY;
        ty += tdy;
      }
      _seen.add(cx * size + cy);
    }
  }
}
