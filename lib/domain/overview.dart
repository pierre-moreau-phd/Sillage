/// Bilan de toutes les sorties : totaux, régularité, sorties extrêmes.
library;

import 'totals.dart';

/// Bilan d'un ensemble d'activités.
class Overview {
  /// Crée un bilan.
  const Overview({
    required this.recent,
    required this.year,
    required this.all,
    required this.weekStreak,
    this.farthest,
    this.longest,
    this.highest,
  });

  /// Total des [recentWeeks] dernières semaines glissantes (28 jours).
  final PeriodTotal recent;

  /// Total de l'année civile en cours.
  final PeriodTotal year;

  /// Total depuis la première sortie.
  final PeriodTotal all;

  /// Semaines d'affilée (lundi à dimanche) avec au moins une sortie, jusqu'à aujourd'hui ; une
  /// semaine en cours encore vide ne casse pas la suite.
  final int weekStreak;

  /// Plus longue distance ; null sans sortie.
  final ActivitySummary? farthest;

  /// Plus long temps de déplacement ; null sans sortie.
  final ActivitySummary? longest;

  /// Plus grand dénivelé positif ; null si aucune sortie n'a d'altitude.
  final ActivitySummary? highest;
}

/// Nombre de semaines de [Overview.recent].
const int recentWeeks = 4;

/// Bilan de [all] à l'instant [now]. À égalité, la sortie la plus ancienne garde la place.
Overview overviewOf(Iterable<ActivitySummary> all, {required DateTime now}) {
  final list = all.toList()..sort((a, b) => a.start.compareTo(b.start));
  final local = now.toLocal();
  final since = now.subtract(const Duration(days: 7 * recentWeeks));
  final newYear = DateTime(local.year);
  final mondays = {for (final a in list) mondayOf(a.start)};
  var week = mondayOf(now), streak = 0;
  DateTime before(DateTime monday) => DateTime(monday.year, monday.month, monday.day - 7);
  if (!mondays.contains(week)) week = before(week);
  while (mondays.contains(week)) {
    streak++;
    week = before(week);
  }
  return Overview(
    recent: totalOf(list.where((a) => a.start.isAfter(since)), since),
    year: totalOf(list.where((a) => a.start.toLocal().year == local.year), newYear),
    all: totalOf(list, list.isEmpty ? local : list.first.start),
    weekStreak: streak,
    farthest: _best(list, (a) => a.distance),
    longest: _best(list, (a) => a.moving),
    highest: _best(list, (a) => a.elevationGain),
  );
}

ActivitySummary? _best(List<ActivitySummary> list, double? Function(ActivitySummary) of) {
  ActivitySummary? best;
  for (final a in list) {
    final v = of(a);
    if (v == null || v <= 0) continue;
    if (best == null || v > of(best)!) best = a;
  }
  return best;
}
