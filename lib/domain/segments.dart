/// Segments : portions de parcours et passages dessus.
library;

import 'equality.dart';
import 'json.dart';
import 'models.dart';
import 'sport.dart';
import 'src/segment_match.dart';
import 'src/track_filter.dart';

/// Distance maximale entre le départ (ou l'arrivée) du segment et le tracé, en mètres.
const double segmentEndpointTolerance = 25;

/// Écart maximal toléré entre le tracé et le segment, en mètres.
const double segmentTrackTolerance = 30;

/// Part minimale de la longueur du segment suivie à moins de [segmentTrackTolerance].
const double segmentMinCoverage = 0.9;

/// Longueur minimale d'un segment, en mètres (S5) : en dessous, deux points pris à l'arrêt
/// feraient un segment « franchi » à chaque passage.
const double segmentMinLength = 10;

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
/// Lève `RangeError` si les indices sont hors de `a.points`, si `startIndex >= endIndex` ou si
/// la portion mesure moins de [segmentMinLength] (10 m).
Segment segmentFromActivity(Activity a, int startIndex, int endIndex, String name) {
  final count = a.points.length;
  RangeError.checkValueInInterval(startIndex, 0, count - 1, 'startIndex');
  RangeError.checkValueInInterval(endIndex, 0, count - 1, 'endIndex');
  if (startIndex >= endIndex) {
    throw RangeError.value(startIndex, 'startIndex', 'doit être inférieur à endIndex ($endIndex)');
  }
  final points = a.points.sublist(startIndex, endIndex + 1);
  var length = 0.0;
  for (var i = 1; i < points.length; i++) {
    length += pointDistance(points[i - 1], points[i]);
  }
  if (length < segmentMinLength) {
    throw RangeError.value(endIndex, 'endIndex', 'portion de moins de $segmentMinLength m');
  }
  return Segment(
    id: newId(),
    name: name,
    sport: a.sport,
    path: [for (final p in points) (p.lat, p.lon)],
    length: length,
  );
}

/// Passages de [a] sur [s], dans l'ordre du temps ; vide si le sport diffère.
///
/// Un passage : départ et arrivée à moins de [segmentEndpointTolerance] (25 m), parcourus dans
/// le bon sens, tracé à moins de [segmentTrackTolerance] (30 m) du segment sur au moins
/// [segmentMinCoverage] (90 %) de sa longueur. Plusieurs passages possibles dans une activité.
///
/// Méthode : on repère les visites des zones de départ et d'arrivée (suites de segments du
/// tracé à moins de 25 m). Instant de passage (S5) : franchissement de la ligne perpendiculaire
/// au segment à son extrémité, dans le sens du segment, par un pas franc (15° au plus), temps
/// interpolé entre les deux points qui l'encadrent ; le dernier de la visite au départ, le
/// premier à l'arrivée : un arrêt près d'un repère ne compte pas. Sans franchissement franc
/// (tracé qui rejoint ou quitte le segment de côté), passage au plus près, interpolé, dans la
/// partie en mouvement de la visite (après son dernier arrêt au départ, avant son premier
/// arrêt à l'arrivée ; arrêt = pas plus lent que `Sport.autoPauseSpeed`). Une arrivée est appariée au départ en attente le plus récent dont le tracé
/// intermédiaire couvre le segment : échantillons tous les 5 m au plus, couverts dans l'ordre
/// (sens du segment) par un tracé à moins de 30 m, pour au moins 90 % d'entre eux.
/// `seconds` = instant d'arrivée − instant de départ, interpolés (pas arrondis à la seconde).
List<SegmentEffort> findEfforts(Segment s, Activity a) =>
    s.sport == a.sport ? matchEfforts(s, a) : const [];
