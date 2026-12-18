/// Forme d'un tracé : quelques points en mètres, pour le dessiner en petit sans relire le GPS.
library;

import 'dart:math' as math;

import 'geo.dart';

/// Nombre de points d'une forme : assez pour une pastille d'une cinquantaine de pixels.
const int shapePoints = 64;

/// Forme d'un tracé, projetée à plat autour de son centre.
class TrackShape {
  /// Crée une forme.
  const TrackShape({required this.lat, required this.lon, required this.points});

  /// Centre du cadre du tracé, en degrés.
  final double lat, lon;

  /// Points en mètres depuis le centre : x vers l'est, y vers le nord.
  final List<(double x, double y)> points;

  /// Les mêmes points, en mètres depuis un autre centre (superposer plusieurs formes).
  List<(double x, double y)> from(double lat0, double lon0) {
    final dx = (lon - lon0) * _meters * math.cos(lat0 * math.pi / 180);
    final dy = (lat - lat0) * _meters;
    return [for (final (x, y) in points) (x + dx, y + dy)];
  }
}

const double _meters = earthRadius * math.pi / 180;

/// Forme du tracé [path] (degrés) : [count] points au plus, régulièrement espacés le long du
/// parcours, le premier et le dernier gardés ; null sans point.
TrackShape? shapeOf(List<(double lat, double lon)> path, {int count = shapePoints}) {
  if (path.isEmpty) return null;
  var (south, west) = path.first;
  var (north, east) = path.first;
  for (final (lat, lon) in path) {
    south = math.min(south, lat);
    north = math.max(north, lat);
    west = math.min(west, lon);
    east = math.max(east, lon);
  }
  final lat0 = (south + north) / 2, lon0 = (west + east) / 2;
  final kx = _meters * math.cos(lat0 * math.pi / 180);
  final flat = [for (final (lat, lon) in path) ((lon - lon0) * kx, (lat - lat0) * _meters)];
  return TrackShape(lat: lat0, lon: lon0, points: _spaced(flat, count));
}

List<(double, double)> _spaced(List<(double, double)> flat, int count) {
  if (flat.length <= count) return flat;
  double step(int i) {
    final (x0, y0) = flat[i - 1];
    final (x1, y1) = flat[i];
    return math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
  }

  var total = 0.0;
  for (var i = 1; i < flat.length; i++) {
    total += step(i);
  }
  final every = total / (count - 1);
  final out = [flat.first];
  var along = 0.0;
  for (var i = 1; i < flat.length - 1; i++) {
    along += step(i);
    if (along >= every * out.length) out.add(flat[i]);
  }
  return out..add(flat.last);
}

/// Formes du secteur le plus fréquenté de [all], et son centre : celles dont le centre tombe dans
/// la même case de [_sector] degrés que le plus grand nombre de sorties, ou juste à côté.
({double lat, double lon, List<TrackShape> shapes})? busiestArea(Iterable<TrackShape> all) {
  (int, int) cell(TrackShape s) => ((s.lat / _sector).floor(), (s.lon / _sector).floor());
  final cells = <(int, int), int>{};
  for (final s in all) {
    cells.update(cell(s), (n) => n + 1, ifAbsent: () => 1);
  }
  if (cells.isEmpty) return null;
  final (y, x) = cells.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  final near = [
    for (final s in all)
      if (cell(s) case (final sy, final sx) when (sy - y).abs() <= 1 && (sx - x).abs() <= 1) s,
  ];
  return (lat: near.first.lat, lon: near.first.lon, shapes: near);
}

/// Côté d'une case de [busiestArea], en degrés (environ 11 km du nord au sud).
const double _sector = 0.1;
