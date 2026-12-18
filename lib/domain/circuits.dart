/// Circuits : boucles proposées pour une distance et un type de sortie (décision 008).
library;

import 'dart:math' as math;

import 'geo.dart';
import 'json.dart';
import 'sport.dart';

/// Type de circuit : terrain recherché, sport de la sortie et distances proposées (km).
enum CircuitKind {
  /// Course sur route et chemins faciles.
  run(Sport.run, minKm: 3, maxKm: 42, usualKm: 10),

  /// Course nature : chemins, forêts, hors des villes.
  trail(Sport.run, minKm: 3, maxKm: 50, usualKm: 12),

  /// Vélo de route : petites routes goudronnées.
  road(Sport.ride, minKm: 10, maxKm: 120, usualKm: 40),

  /// Vélo tout chemin.
  gravel(Sport.ride, minKm: 10, maxKm: 100, usualKm: 30),

  /// Marche.
  walk(Sport.walk, minKm: 2, maxKm: 20, usualKm: 5),

  /// Randonnée : sentiers balisés de préférence.
  hike(Sport.hike, minKm: 3, maxKm: 40, usualKm: 12);

  const CircuitKind(this.sport, {required this.minKm, required this.maxKm, required this.usualKm});

  /// Sport de la sortie qui suit ce circuit.
  final Sport sport;

  /// Distances proposées, en km : plus courte, plus longue, et celle affichée au départ.
  final int minKm, maxKm, usualKm;

  /// Premier type du sport [sport] ; course pour un sport sans circuit.
  static CircuitKind forSport(Sport sport) =>
      values.firstWhere((k) => k.sport == sport, orElse: () => run);
}

/// Un point d'un circuit, sans heure.
typedef CircuitPoint = ({double lat, double lon, double? ele});

/// Une boucle calculée sur les routes et chemins d'OpenStreetMap.
class Circuit {
  /// Crée un circuit ; la part repassée est mesurée sur [points] si elle n'est pas donnée.
  Circuit({
    required this.kind,
    required this.distance,
    required this.points,
    this.gain,
    this.paths,
    double? repeated,
  }) : repeated = repeated ?? repeatedShare(points);

  /// Relit [toJson].
  factory Circuit.fromJson(Map<String, Object?> json) => Circuit(
    kind: CircuitKind.values.byName(json['kind']! as String),
    distance: (json['distance']! as num).toDouble(),
    gain: readDoubleOrNull(json['gain']),
    paths: readDoubleOrNull(json['paths']),
    repeated: (json['repeated']! as num).toDouble(),
    points: [
      for (final p in json['points']! as List)
        if (p case [final num lat, final num lon, final num? ele])
          (lat: lat.toDouble(), lon: lon.toDouble(), ele: ele?.toDouble()),
    ],
  );

  /// Type demandé.
  final CircuitKind kind;

  /// Longueur en mètres, d'après le calcul d'itinéraire.
  final double distance;

  /// Dénivelé positif en mètres, d'après un modèle de relief ; null : inconnu.
  final double? gain;

  /// Part du circuit (0 à 1) sur chemin ou sentier, d'après OpenStreetMap ; null : inconnue.
  final double? paths;

  /// Part du circuit (0 à 1) parcourue deux fois ([repeatedShare]).
  final double repeated;

  /// Tracé ; le dernier point rejoint le premier.
  final List<CircuitPoint> points;

  /// Forme JSON.
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'distance': distance,
    'gain': ?gain,
    'paths': ?paths,
    'repeated': repeated,
    'points': [
      for (final p in points) [p.lat, p.lon, p.ele],
    ],
  };
}

/// Pas de mesure, distance sous laquelle deux passages se confondent, et écart le long du
/// parcours au-delà duquel c'est un second passage, en mètres.
const _step = 15.0, _near = 20.0, _apart = 150.0;

/// Part (0 à 1) d'une boucle qui repasse à moins de 20 m d'un autre de ses passages : aller et
/// retour par le même chemin, ou tronçon emprunté deux fois.
double repeatedShare(List<CircuitPoint> loop) {
  final points = _every(loop, _step);
  final count = points.length;
  if (count < 2) return 0;
  const dLat = _near / (earthRadius * math.pi / 180);
  final dLon = dLat / math.max(0.01, math.cos(points.first.lat * math.pi / 180));
  (int, int) cell(CircuitPoint p) => ((p.lat / dLat).floor(), (p.lon / dLon).floor());
  final cells = <(int, int), List<int>>{};
  for (var i = 0; i < count; i++) {
    (cells[cell(points[i])] ??= []).add(i);
  }
  bool twice(int i) {
    final p = points[i];
    final (y, x) = cell(p);
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        for (final j in cells[(y + dy, x + dx)] ?? const <int>[]) {
          final along = (i - j).abs();
          if (math.min(along, count - along) * _step <= _apart) continue;
          if (distanceMeters(p.lat, p.lon, points[j].lat, points[j].lon) < _near) return true;
        }
      }
    }
    return false;
  }

  var repeated = 0;
  for (var i = 0; i < count; i++) {
    if (twice(i)) repeated++;
  }
  return repeated / count;
}

/// Points tous les [step] mètres le long de [line].
List<CircuitPoint> _every(List<CircuitPoint> line, double step) {
  if (line.isEmpty) return const [];
  final out = [line.first];
  var need = step;
  for (var i = 1; i < line.length; i++) {
    final a = line[i - 1], b = line[i];
    final length = distanceMeters(a.lat, a.lon, b.lat, b.lon);
    var at = 0.0;
    while (length - at >= need) {
      at += need;
      final f = at / length;
      out.add((lat: a.lat + (b.lat - a.lat) * f, lon: a.lon + (b.lon - a.lon) * f, ele: null));
      need = step;
    }
    need -= length - at;
  }
  return out;
}
