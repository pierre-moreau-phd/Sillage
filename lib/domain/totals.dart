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

/// Totaux d'une période : semaine (du lundi au dimanche), mois, année…
class PeriodTotal {
  /// Crée un total.
  const PeriodTotal({
    required this.start,
    required this.distance,
    required this.moving,
    required this.elevationGain,
    required this.count,
    this.elevationPartial = false,
  });

  /// Début de la période (00:00, heure locale) : le lundi, le 1er du mois…
  final DateTime start;

  /// Distance totale, en mètres.
  final double distance;

  /// Temps de déplacement total, en secondes.
  final double moving;

  /// Dénivelé positif total en mètres des activités qui ont une altitude ; null si aucune n'en a
  /// (inconnu, pas 0 : relecture S4 4.3).
  final double? elevationGain;

  /// Vrai si certaines activités de la période, pas toutes, ont une altitude : la somme est
  /// partielle.
  final bool elevationPartial;

  /// Nombre d'activités.
  final int count;

  @override
  bool operator ==(Object other) =>
      other is PeriodTotal &&
      other.start == start &&
      other.distance == distance &&
      other.moving == moving &&
      other.elevationGain == elevationGain &&
      other.elevationPartial == elevationPartial &&
      other.count == count;

  @override
  int get hashCode => Object.hash(start, distance, moving, elevationGain, count);
}

/// Totaux des [weeks] dernières semaines, la plus ancienne d'abord ; la dernière est celle qui
/// contient [now]. Semaines du lundi au dimanche en heure locale, d'après le départ de chaque
/// activité. Les semaines vides sont présentes (totaux à 0) : la liste a toujours [weeks]
/// éléments.
List<PeriodTotal> weeklyTotals(
  Iterable<ActivitySummary> all, {
  int weeks = 12,
  required DateTime now,
}) {
  final monday = mondayOf(now);
  return _byPeriod(all, mondayOf, [
    for (var k = weeks - 1; k >= 0; k--) DateTime(monday.year, monday.month, monday.day - 7 * k),
  ]);
}

/// Totaux des [months] derniers mois civils (heure locale), mêmes règles que [weeklyTotals].
List<PeriodTotal> monthlyTotals(
  Iterable<ActivitySummary> all, {
  int months = 12,
  required DateTime now,
}) {
  final local = now.toLocal();
  return _byPeriod(all, _monthOf, [
    for (var k = months - 1; k >= 0; k--) DateTime(local.year, local.month - k),
  ]);
}

/// Total de [all], rangé au début [start].
PeriodTotal totalOf(Iterable<ActivitySummary> all, DateTime start) =>
    _byPeriod(all, (_) => start, [start]).single;

/// Somme de chaque période qui commence à l'un des [starts] ; [startOf] donne celle d'un départ.
List<PeriodTotal> _byPeriod(
  Iterable<ActivitySummary> all,
  DateTime Function(DateTime) startOf,
  List<DateTime> starts,
) {
  final groups = {for (final s in starts) s: <ActivitySummary>[]};
  for (final a in all) {
    groups[startOf(a.start)]?.add(a);
  }
  return [for (final MapEntry(key: start, value: group) in groups.entries) _sum(start, group)];
}

PeriodTotal _sum(DateTime start, List<ActivitySummary> group) {
  var distance = 0.0, moving = 0.0, known = 0;
  double? gain;
  for (final a in group) {
    distance += a.distance;
    moving += a.moving;
    if (a.elevationGain case final g?) {
      gain = (gain ?? 0) + g;
      known++;
    }
  }
  return PeriodTotal(
    start: start,
    distance: distance,
    moving: moving,
    elevationGain: gain,
    count: group.length,
    elevationPartial: gain != null && known < group.length,
  );
}

/// Lundi 00:00, heure locale, de la semaine de [t].
DateTime mondayOf(DateTime t) {
  final local = t.toLocal();
  return DateTime(local.year, local.month, local.day - (local.weekday - 1));
}

DateTime _monthOf(DateTime t) {
  final local = t.toLocal();
  return DateTime(local.year, local.month);
}
