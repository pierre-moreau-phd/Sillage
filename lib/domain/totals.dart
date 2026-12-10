/// Résumés d'activités et totaux par semaine.
library;

import 'json.dart';
import 'models.dart';
import 'sport.dart';
import 'stats.dart';

/// Ce que la liste des activités affiche, sans le tracé.
class ActivitySummary {
  /// Crée un résumé.
  const ActivitySummary({
    required this.id,
    required this.sport,
    required this.name,
    required this.start,
    required this.distance,
    required this.moving,
    this.elevationGain,
    required this.avgSpeed,
  });

  /// Résumé d'une activité et de ses statistiques.
  factory ActivitySummary.of(Activity a, ActivityStats s) => ActivitySummary(
    id: a.id,
    sport: a.sport,
    name: a.name,
    start: a.start,
    distance: s.distance,
    moving: s.moving,
    elevationGain: s.elevationGain,
    avgSpeed: s.avgSpeed,
  );

  /// Lit un résumé écrit par [toJson].
  factory ActivitySummary.fromJson(Map<String, Object?> json) => ActivitySummary(
    id: json['id']! as String,
    sport: Sport.values.byName(json['sport']! as String),
    name: json['name']! as String,
    start: readUtc(json['start']),
    distance: readDouble(json['distance']),
    moving: readDouble(json['moving']),
    elevationGain: readDoubleOrNull(json['elevationGain']),
    avgSpeed: readDouble(json['avgSpeed']),
  );

  /// Identifiant de l'activité.
  final String id;

  /// Sport.
  final Sport sport;

  /// Nom affiché.
  final String name;

  /// Départ, en UTC.
  final DateTime start;

  /// Distance, en mètres.
  final double distance;

  /// Temps de déplacement, en secondes.
  final double moving;

  /// Dénivelé positif en mètres ; null sans altitude.
  final double? elevationGain;

  /// Vitesse moyenne, en m/s.
  final double avgSpeed;

  /// Forme JSON ; `sport` par son nom, `start` en ISO 8601 UTC.
  Map<String, Object?> toJson() => {
    'id': id,
    'sport': sport.name,
    'name': name,
    'start': writeUtc(start),
    'distance': distance,
    'moving': moving,
    'elevationGain': elevationGain,
    'avgSpeed': avgSpeed,
  };

  @override
  bool operator ==(Object other) =>
      other is ActivitySummary &&
      other.id == id &&
      other.sport == sport &&
      other.name == name &&
      other.start == start &&
      other.distance == distance &&
      other.moving == moving &&
      other.elevationGain == elevationGain &&
      other.avgSpeed == avgSpeed;

  @override
  int get hashCode =>
      Object.hash(id, sport, name, start, distance, moving, elevationGain, avgSpeed);
}

/// Totaux d'une semaine (du lundi au dimanche).
class WeekTotal {
  /// Crée un total.
  const WeekTotal({
    required this.weekStart,
    required this.distance,
    required this.moving,
    required this.elevationGain,
    required this.count,
    this.elevationPartial = false,
  });

  /// Lundi 00:00, en heure locale.
  final DateTime weekStart;

  /// Distance totale, en mètres.
  final double distance;

  /// Temps de déplacement total, en secondes.
  final double moving;

  /// Dénivelé positif total en mètres des activités qui ont une altitude ; null si aucune n'en a
  /// (inconnu, pas 0 : relecture S4 4.3).
  final double? elevationGain;

  /// Vrai si certaines activités de la semaine, pas toutes, ont une altitude : la somme est
  /// partielle.
  final bool elevationPartial;

  /// Nombre d'activités.
  final int count;

  @override
  bool operator ==(Object other) =>
      other is WeekTotal &&
      other.weekStart == weekStart &&
      other.distance == distance &&
      other.moving == moving &&
      other.elevationGain == elevationGain &&
      other.elevationPartial == elevationPartial &&
      other.count == count;

  @override
  int get hashCode => Object.hash(weekStart, distance, moving, elevationGain, count);
}

/// Totaux des [weeks] dernières semaines, la plus ancienne d'abord ; la dernière est celle qui
/// contient [now]. Semaines du lundi au dimanche en heure locale, d'après le départ de chaque
/// activité. Les semaines vides sont présentes (totaux à 0) : la liste a toujours [weeks]
/// éléments.
List<WeekTotal> weeklyTotals(
  Iterable<ActivitySummary> all, {
  int weeks = 12,
  required DateTime now,
}) {
  if (weeks <= 0) return const [];
  final monday = _mondayOf(now);
  final starts = [
    for (var k = weeks - 1; k >= 0; k--) DateTime(monday.year, monday.month, monday.day - 7 * k),
  ];
  final index = {for (var i = 0; i < weeks; i++) starts[i]: i};
  final distance = List<double>.filled(weeks, 0), moving = List<double>.filled(weeks, 0);
  final gain = List<double?>.filled(weeks, null), count = List<int>.filled(weeks, 0);
  final withoutGain = List<int>.filled(weeks, 0);
  for (final s in all) {
    final i = index[_mondayOf(s.start)];
    if (i == null) continue;
    distance[i] += s.distance;
    moving[i] += s.moving;
    final g = s.elevationGain;
    if (g == null) {
      withoutGain[i]++;
    } else {
      gain[i] = (gain[i] ?? 0) + g;
    }
    count[i]++;
  }
  return [
    for (var i = 0; i < weeks; i++)
      WeekTotal(
        weekStart: starts[i],
        distance: distance[i],
        moving: moving[i],
        elevationGain: gain[i],
        count: count[i],
        elevationPartial: gain[i] != null && withoutGain[i] > 0,
      ),
  ];
}

/// Lundi 00:00, heure locale, de la semaine de [t].
DateTime _mondayOf(DateTime t) {
  final local = t.toLocal();
  return DateTime(local.year, local.month, local.day - (local.weekday - 1));
}
