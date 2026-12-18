/// Évolution d'une sortie à l'autre, et comparaison aux sorties de distance proche.
library;

import 'sport.dart';
import 'totals.dart';

/// Ce qu'une sortie apporte aux courbes de tendance.
class TrendPoint {
  /// Crée un point.
  const TrendPoint({
    required this.id,
    required this.sport,
    required this.start,
    required this.distance,
    required this.avgSpeed,
    this.avgHr,
    this.avgCadence,
    this.vo2max,
    this.trainingLoad,
  });

  /// Activité.
  final String id;

  /// Sport.
  final Sport sport;

  /// Départ, en UTC.
  final DateTime start;

  /// Distance, en mètres.
  final double distance;

  /// Vitesse moyenne, en m/s.
  final double avgSpeed;

  /// Cardio moyen (bpm), s'il est connu.
  final int? avgHr;

  /// Cadence moyenne, si elle est connue.
  final int? avgCadence;

  /// VO2 max estimée par la montre, si elle est connue.
  final double? vo2max;

  /// Charge d'entraînement donnée par la montre, si elle est connue.
  final double? trainingLoad;

  /// Mètres parcourus par battement de cœur ; null sans cardio.
  double? get metersPerBeat => switch (avgHr) {
    final hr? when hr > 0 && avgSpeed > 0 => avgSpeed * 60 / hr,
    _ => null,
  };
}

/// Écart de distance maximal (part) entre deux sorties « de distance proche ».
const double similarDistance = 0.1;

/// Place d'une sortie parmi celles du même sport et de distance proche.
class Comparison {
  /// Crée une comparaison.
  const Comparison({
    required this.rank,
    required this.others,
    required this.meanSpeed,
    this.meanHr,
  });

  /// Rang de la vitesse moyenne (1 = la plus rapide), sortie comprise.
  final int rank;

  /// Nombre d'autres sorties comparées (au moins 1).
  final int others;

  /// Vitesse moyenne (m/s) des autres sorties, une voix par sortie.
  final double meanSpeed;

  /// Cardio moyen (bpm) des autres sorties qui en ont un ; null sinon.
  final double? meanHr;
}

/// Compare [me] aux autres sorties de [all] du même sport, à [similarDistance] près ; null s'il
/// n'y en a aucune.
Comparison? compareToSimilar(TrendPoint me, Iterable<TrendPoint> all) {
  final others = [
    for (final p in all)
      if (p.id != me.id &&
          p.sport == me.sport &&
          p.avgSpeed > 0 &&
          (p.distance - me.distance).abs() <= similarDistance * me.distance)
        p,
  ];
  if (others.isEmpty || me.avgSpeed <= 0) return null;
  final hrs = [for (final p in others) ?p.avgHr];
  return Comparison(
    rank: 1 + others.where((p) => p.avgSpeed > me.avgSpeed).length,
    others: others.length,
    meanSpeed: others.fold(0.0, (s, p) => s + p.avgSpeed) / others.length,
    meanHr: hrs.isEmpty ? null : hrs.fold(0, (s, h) => s + h) / hrs.length,
  );
}

/// Charge d'entraînement cumulée de chacune des [weeks] dernières semaines (lundi à dimanche),
/// la plus ancienne d'abord ; 0 sans charge connue.
List<(DateTime start, double load)> weeklyLoads(
  Iterable<TrendPoint> all, {
  int weeks = 12,
  required DateTime now,
}) {
  final monday = mondayOf(now);
  final loads = {
    for (var k = weeks - 1; k >= 0; k--)
      DateTime(monday.year, monday.month, monday.day - 7 * k): 0.0,
  };
  for (final p in all) {
    final week = mondayOf(p.start);
    if (loads[week] case final sum?) loads[week] = sum + (p.trainingLoad ?? 0);
  }
  return [for (final e in loads.entries) (e.key, e.value)];
}
