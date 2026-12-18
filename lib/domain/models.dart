/// Modèles de base : point GPS, intervalle de temps, activité.
///
/// Unités internes : mètres, secondes, degrés WGS84, temps UTC.
library;

import 'dart:math';

import 'equality.dart';
import 'sport.dart';
import 'watch.dart';

/// Un point GPS.
class TrackPoint {
  /// Crée un point ; [time] doit être en UTC.
  const TrackPoint({
    required this.time,
    required this.lat,
    required this.lon,
    this.ele,
    this.accuracy,
    this.hr,
    this.cadence,
    this.power,
    this.odometer,
  });

  /// Instant du point, en UTC.
  final DateTime time;

  /// Latitude, en degrés WGS84.
  final double lat;

  /// Longitude, en degrés WGS84.
  final double lon;

  /// Altitude en mètres (GPS ou fichier) ; null si inconnue.
  final double? ele;

  /// Précision horizontale en mètres ; null pour un point importé.
  final double? accuracy;

  /// Fréquence cardiaque en battements par minute, si le fichier en contient.
  final int? hr;

  /// Cadence : pas par minute (les deux pieds) à pied, tours par minute à vélo ; null si le
  /// fichier n'en a pas ou à l'arrêt.
  final int? cadence;

  /// Puissance en watts (mesurée par la montre ou un capteur), si le fichier en contient.
  final int? power;

  /// Distance parcourue depuis le départ d'après la montre, en mètres (fichier FIT) ; null sans
  /// montre. Donnée à tous les points d'un tracé ou à aucun, jamais décroissante. Au premier
  /// point : les mètres courus avant le signal GPS.
  final double? odometer;

  /// Le même point sans [odometer].
  TrackPoint withoutOdometer() => TrackPoint(
    time: time,
    lat: lat,
    lon: lon,
    ele: ele,
    accuracy: accuracy,
    hr: hr,
    cadence: cadence,
    power: power,
  );

  @override
  bool operator ==(Object other) =>
      other is TrackPoint &&
      other.time == time &&
      other.lat == lat &&
      other.lon == lon &&
      other.ele == ele &&
      other.accuracy == accuracy &&
      other.hr == hr &&
      other.cadence == cadence &&
      other.power == power &&
      other.odometer == odometer;

  @override
  int get hashCode => Object.hash(time, lat, lon, ele, accuracy, hr, cadence, power, odometer);

  @override
  String toString() => 'TrackPoint(${time.toIso8601String()}, $lat, $lon, ele: $ele)';
}

/// Intervalle de temps [start, end], en UTC (une pause manuelle, par exemple).
class TimeRange {
  /// Crée un intervalle ; [start] ≤ [end].
  const TimeRange(this.start, this.end);

  /// Début, en UTC.
  final DateTime start;

  /// Fin, en UTC.
  final DateTime end;

  /// Durée, en secondes.
  double get seconds => end.difference(start).inMicroseconds / Duration.microsecondsPerSecond;

  @override
  bool operator ==(Object other) => other is TimeRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'TimeRange(${start.toIso8601String()} → ${end.toIso8601String()})';
}

/// Valeurs permises pour [Activity.source].
abstract final class ActivitySource {
  /// Enregistrée par Sillage.
  static const record = 'record';

  /// Importée d'un fichier GPX.
  static const gpx = 'gpx';

  /// Importée d'un fichier TCX.
  static const tcx = 'tcx';

  /// Importée d'un fichier FIT.
  static const fit = 'fit';

  /// Reçue de la montre par la synchro Garmin (essai S4, m11).
  static const garmin = 'garmin';
}

/// Une sortie : son tracé nettoyé, ses pauses manuelles et ce qui la décrit.
class Activity {
  /// Crée une activité. [points] n'est pas vide et [start] = `points.first.time`.
  const Activity({
    required this.id,
    required this.sport,
    required this.name,
    required this.start,
    required this.points,
    this.pauses = const [],
    required this.source,
    this.watch,
  });

  /// Identifiant aléatoire de 16 caractères hexadécimaux (voir [newId]).
  final String id;

  /// Sport pratiqué.
  final Sport sport;

  /// Nom affiché ; vide si le fichier importé n'en donne pas (l'appelant en choisit un).
  final String name;

  /// Départ, en UTC : instant du premier point.
  final DateTime start;

  /// Points nettoyés par `cleanTrack`, dans l'ordre du temps ; jamais vide.
  final List<TrackPoint> points;

  /// Pauses manuelles, dans l'ordre et sans chevauchement.
  ///
  /// Règle : aucun point n'est gardé pendant une pause ; l'écart entre le dernier point avant
  /// la pause et le premier point après ne compte ni en distance ni en temps de déplacement.
  final List<TimeRange> pauses;

  /// Origine : une des valeurs de [ActivitySource] (`record`, `gpx`, `tcx`, `fit`).
  final String source;

  /// Chiffres calculés par la montre ; null si la sortie n'en vient pas (ou n'a pas été relue).
  final WatchData? watch;

  /// Copie avec un autre nom ou un autre sport (renommer, corriger le sport).
  Activity copyWith({String? id, String? name, Sport? sport, String? source, WatchData? watch}) =>
      Activity(
        id: id ?? this.id,
        sport: sport ?? this.sport,
        name: name ?? this.name,
        start: start,
        points: points,
        pauses: pauses,
        source: source ?? this.source,
        watch: watch ?? this.watch,
      );

  @override
  bool operator ==(Object other) =>
      other is Activity &&
      other.id == id &&
      other.sport == sport &&
      other.name == name &&
      other.start == start &&
      other.source == source &&
      other.watch == watch &&
      sameItems(other.pauses, pauses) &&
      sameItems(other.points, points);

  @override
  int get hashCode => Object.hash(
    id,
    sport,
    name,
    start,
    source,
    watch,
    Object.hashAll(pauses),
    Object.hashAll(points),
  );

  @override
  String toString() => 'Activity($id, ${sport.name}, "$name", ${points.length} points)';
}

final Random _idRandom = Random.secure();

/// Nouvel identifiant aléatoire : 16 caractères hexadécimaux minuscules (64 bits).
///
/// Sert aux activités et aux segments.
String newId() {
  final buffer = StringBuffer();
  for (var i = 0; i < 8; i++) {
    buffer.write(_idRandom.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
