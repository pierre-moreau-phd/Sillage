/// Records personnels par sport et par distance.
library;

import 'models.dart';
import 'sport.dart';
import 'stats.dart';

/// Distances cibles des records pour [s], en mètres, croissantes.
///
/// Course et marche : 400, 1000, 1609, 5000, 10000, 21097, 42195.
/// Vélo : 5000, 10000, 20000, 40000, 100000. Randonnée : 1000, 5000, 10000. Autre : aucune
/// (sport inconnu : un « record du 10 km » mêlerait ski, roller et kayak).
List<int> bestEffortTargets(Sport s) => switch (s) {
  Sport.run || Sport.walk => const [400, 1000, 1609, 5000, 10000, 21097, 42195],
  Sport.ride => const [5000, 10000, 20000, 40000, 100000],
  Sport.hike => const [1000, 5000, 10000],
  Sport.other => const [],
};

/// Meilleur temps d'un sport sur une distance cible, toutes activités confondues.
class PersonalRecord {
  /// Crée un record.
  const PersonalRecord({
    required this.sport,
    required this.target,
    required this.seconds,
    required this.activityId,
    required this.date,
  });

  /// Sport du record.
  final Sport sport;

  /// Distance cible, en mètres (une valeur de [bestEffortTargets]).
  final int target;

  /// Meilleur temps, en secondes.
  final double seconds;

  /// Activité où il a été réalisé.
  final String activityId;

  /// Départ de cette activité, en UTC.
  final DateTime date;

  @override
  bool operator ==(Object other) =>
      other is PersonalRecord &&
      other.sport == sport &&
      other.target == target &&
      other.seconds == seconds &&
      other.activityId == activityId &&
      other.date == date;

  @override
  int get hashCode => Object.hash(sport, target, seconds, activityId, date);
}

/// Meilleur temps par sport et par distance cible sur toutes les activités, d'après
/// `ActivityStats.bestEfforts`. Trié par sport (ordre de `Sport.values`) puis par distance.
/// À égalité de temps, la plus ancienne activité garde le record.
///
/// Précision (S1) : seules comptent les distances de [bestEffortTargets] du sport de l'activité
/// (des statistiques calculées avant un changement de sport ne mélangent pas les tableaux).
/// À égalité de temps et de date, la première activité rencontrée garde le record.
List<PersonalRecord> personalRecords(Iterable<(Activity, ActivityStats)> all) {
  final best = <(Sport, int), PersonalRecord>{};
  for (final (a, stats) in all) {
    final targets = bestEffortTargets(a.sport);
    for (final MapEntry(key: target, value: seconds) in stats.bestEfforts.entries) {
      if (!targets.contains(target) || !seconds.isFinite || seconds <= 0) continue;
      final current = best[(a.sport, target)];
      final better =
          current == null ||
          seconds < current.seconds ||
          (seconds == current.seconds && a.start.isBefore(current.date));
      if (!better) continue;
      best[(a.sport, target)] = PersonalRecord(
        sport: a.sport,
        target: target,
        seconds: seconds,
        activityId: a.id,
        date: a.start,
      );
    }
  }
  return best.values.toList()..sort((x, y) {
    final c = x.sport.index.compareTo(y.sport.index);
    return c != 0 ? c : x.target.compareTo(y.target);
  });
}
