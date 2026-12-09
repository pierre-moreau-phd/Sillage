/// Records personnels par sport et par distance.
library;

import 'models.dart';
import 'sport.dart';
import 'stats.dart';

/// Distances cibles des records pour [s], en mètres, croissantes.
///
/// Course et marche : 400, 1000, 1609, 5000, 10000, 21097, 42195.
/// Vélo : 5000, 10000, 20000, 40000, 100000. Randonnée : 1000, 5000, 10000.
List<int> bestEffortTargets(Sport s) {
  throw UnimplementedError();
}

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
List<PersonalRecord> personalRecords(Iterable<(Activity, ActivityStats)> all) {
  throw UnimplementedError();
}
