/// Segments : portions de parcours et passages dessus.
library;

import 'equality.dart';
import 'json.dart';
import 'models.dart';
import 'sport.dart';

/// Distance maximale entre le départ (ou l'arrivée) du segment et le tracé, en mètres.
const double segmentEndpointTolerance = 25;

/// Écart maximal toléré entre le tracé et le segment, en mètres.
const double segmentTrackTolerance = 30;

/// Part minimale de la longueur du segment suivie à moins de [segmentTrackTolerance].
const double segmentMinCoverage = 0.9;

/// Une portion de parcours, créée à partir d'une activité.
class Segment {
  /// Crée un segment.
  const Segment({
    required this.id,
    required this.name,
    required this.sport,
    required this.path,
    required this.length,
  });

  /// Lit un segment écrit par [toJson].
  factory Segment.fromJson(Map<String, Object?> json) => Segment(
    id: json['id']! as String,
    name: json['name']! as String,
    sport: Sport.values.byName(json['sport']! as String),
    path: readPairs(json['path']),
    length: readDouble(json['length']),
  );

  /// Identifiant aléatoire de 16 caractères hexadécimaux (`newId`).
  final String id;

  /// Nom choisi par l'utilisateur.
  final String name;

  /// Sport de l'activité d'origine ; seuls les passages du même sport comptent.
  final Sport sport;

  /// Tracé du segment, du départ à l'arrivée : (latitude, longitude) en degrés.
  final List<(double lat, double lon)> path;

  /// Longueur le long de [path], en mètres.
  final double length;

  /// Forme JSON ; `sport` par son nom, `path` en paires `[lat, lon]`.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'sport': sport.name,
    'path': writePairs(path),
    'length': length,
  };

  @override
  bool operator ==(Object other) =>
      other is Segment &&
      other.id == id &&
      other.name == name &&
      other.sport == sport &&
      other.length == length &&
      sameItems(other.path, path);

  @override
  int get hashCode => Object.hash(id, name, sport, length, Object.hashAll(path));
}

/// Un passage d'une activité sur un segment.
class SegmentEffort {
  /// Crée un passage.
  const SegmentEffort({
    required this.segmentId,
    required this.activityId,
    required this.startIndex,
    required this.endIndex,
    required this.start,
    required this.seconds,
  });

  /// Lit un passage écrit par [toJson].
  factory SegmentEffort.fromJson(Map<String, Object?> json) => SegmentEffort(
    segmentId: json['segmentId']! as String,
    activityId: json['activityId']! as String,
    startIndex: json['startIndex']! as int,
    endIndex: json['endIndex']! as int,
    start: readUtc(json['start']),
    seconds: readDouble(json['seconds']),
  );

  /// Segment parcouru.
  final String segmentId;

  /// Activité du passage.
  final String activityId;

  /// Indice (dans `Activity.points`) du point le plus proche du départ du segment.
  final int startIndex;

  /// Indice (dans `Activity.points`) du point le plus proche de l'arrivée du segment.
  final int endIndex;

  /// Instant du départ du passage, en UTC.
  final DateTime start;

  /// Temps du passage en secondes (temps écoulé, pauses comprises), juste à 1 s près.
  final double seconds;

  /// Forme JSON ; `start` en ISO 8601 UTC.
  Map<String, Object?> toJson() => {
    'segmentId': segmentId,
    'activityId': activityId,
    'startIndex': startIndex,
    'endIndex': endIndex,
    'start': writeUtc(start),
    'seconds': seconds,
  };

  @override
  bool operator ==(Object other) =>
      other is SegmentEffort &&
      other.segmentId == segmentId &&
      other.activityId == activityId &&
      other.startIndex == startIndex &&
      other.endIndex == endIndex &&
      other.start == start &&
      other.seconds == seconds;

  @override
  int get hashCode => Object.hash(segmentId, activityId, startIndex, endIndex, start, seconds);
}

/// Crée un segment à partir des points [startIndex] à [endIndex] (inclus) de [a].
///
/// Nouvel identifiant (`newId`), sport de [a], [length] mesurée le long du tracé.
/// Lève `RangeError` si les indices sont hors de `a.points` ou si `startIndex >= endIndex`.
Segment segmentFromActivity(Activity a, int startIndex, int endIndex, String name) {
  throw UnimplementedError();
}

/// Passages de [a] sur [s], dans l'ordre du temps ; vide si le sport diffère.
///
/// Un passage : départ et arrivée à moins de [segmentEndpointTolerance] (25 m), parcourus dans
/// le bon sens, tracé à moins de [segmentTrackTolerance] (30 m) du segment sur au moins
/// [segmentMinCoverage] (90 %) de sa longueur. Plusieurs passages possibles dans une activité.
List<SegmentEffort> findEfforts(Segment s, Activity a) {
  throw UnimplementedError();
}
