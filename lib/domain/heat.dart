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
HeatGrid buildHeat(Iterable<List<(double lat, double lon)>> tracks, {int zoom = 16}) {
  throw UnimplementedError();
}
