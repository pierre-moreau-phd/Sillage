/// Meilleurs temps des sorties passées : sert à dire quels records une activité a battus.
library;

import 'dart:convert';

import '../domain/domain.dart';
import 'activity_repository.dart';
import 'rows.dart';

/// Lecture des meilleurs temps (`ActivityStats.bestEfforts`) sans charger toutes les statistiques.
extension EffortHistory on ActivityRepository {
  /// Meilleur temps (s) par distance cible (m) parmi les activités de [sport] parties avant
  /// [before] (strictement). Distance absente : aucune sortie précédente ne l'a atteinte.
  ///
  /// Pourquoi une sous-chaîne : la colonne `stats` porte aussi les profils (300 points chacun,
  /// environ 25 Ko par activité) ; avec 1 000 activités, tout relire ferait passer 25 Mo par le
  /// canal de `sqflite`. SQLite découpe donc seulement l'objet `"bestEfforts":{…}`, écrit par
  /// `ActivityStats.toJson` juste avant `"elevationProfile"`. Si ce découpage échoue (forme
  /// inattendue), la ligne est relue en entier.
  Future<Map<int, double>> bestEffortsBefore(Sport sport, DateTime before) async {
    final best = <int, double>{};
    for (final row in await _bestEffortRows('WHERE sport = ? AND start < ?', [
      sport.name,
      toMillis(before),
    ])) {
      for (final MapEntry(key: target, value: seconds) in row.efforts.entries) {
        if (!seconds.isFinite || seconds <= 0) continue;
        final current = best[target];
        if (current == null || seconds < current) best[target] = seconds;
      }
    }
    return best;
  }

  /// Rang (1 = le plus rapide) de la sortie [id] sur chaque distance qu'elle atteint, et nombre
  /// de sorties de [sport] qui l'ont atteinte, toutes dates confondues.
  Future<Map<int, (int rank, int count)>> bestEffortRanks(Sport sport, String id) async {
    final rows = await _bestEffortRows('WHERE sport = ?', [sport.name]);
    final mine = rows.where((r) => r.id == id).firstOrNull?.efforts ?? const <int, double>{};
    return {
      for (final MapEntry(key: target, value: seconds) in mine.entries)
        target: (
          1 + rows.where((r) => (r.efforts[target] ?? double.infinity) < seconds).length,
          rows.where((r) => r.efforts.containsKey(target)).length,
        ),
    };
  }

  /// Records personnels (`personalRecords` du domaine) sur toutes les activités, d'après les
  /// mêmes morceaux `bestEfforts` (lot S3b, écran Records).
  ///
  /// `personalRecords` ne lit que le sport, l'identifiant, le départ et `bestEfforts` : on lui
  /// passe des activités sans tracé et des statistiques réduites à ces efforts, jamais affichées.
  Future<List<PersonalRecord>> personalBests() async => personalRecords([
    for (final row in await _bestEffortRows('', const []))
      (
        Activity(
          id: row.id,
          sport: row.sport,
          name: '',
          start: row.start,
          points: const [],
          source: '',
        ),
        ActivityStats(
          distance: 0,
          elapsed: 0,
          moving: 0,
          avgSpeed: 0,
          maxSpeed: 0,
          bestEfforts: row.efforts,
        ),
      ),
  ]);

  /// Meilleurs temps de chaque activité retenue par [where] (clause SQL, avec ses [args]).
  Future<List<({String id, Sport sport, DateTime start, Map<int, double> efforts})>>
  _bestEffortRows(String where, List<Object?> args) async {
    final rows = await store.db.rawQuery(
      'SELECT id, sport, start, CASE WHEN b > 0 AND e > b THEN substr(stats, b, e - b) END AS best '
      'FROM (SELECT id, sport, start, stats, instr(stats, ?) AS b, instr(stats, ?) AS e '
      'FROM activities $where)',
      ['"bestEfforts":', '"elevationProfile":', ...args],
    );
    return [
      for (final r in rows)
        (
          id: r['id']! as String,
          sport: Sport.values.byName(r['sport']! as String),
          start: fromMillis(r['start']),
          efforts: _parse(r['best'] as String?) ?? await _full(r['id']! as String),
        ),
    ];
  }

  /// Lit `"bestEfforts":{…},` ; null si le morceau n'est pas du JSON attendu.
  Map<int, double>? _parse(String? piece) {
    if (piece == null) return null;
    final body = piece.trimRight();
    final json = body.endsWith(',') ? body.substring(0, body.length - 1) : body;
    try {
      final decoded = jsonDecode('{$json}');
      if (decoded is! Map<String, Object?>) return null;
      final map = decoded['bestEfforts'];
      if (map is! Map<String, Object?>) return null;
      final result = <int, double>{};
      for (final e in map.entries) {
        final target = int.tryParse(e.key), value = e.value;
        if (target != null && value is num) result[target] = value.toDouble();
      }
      return result;
    } on FormatException {
      return null;
    }
  }

  Future<Map<int, double>> _full(String id) async => (await stats(id))?.bestEfforts ?? const {};
}

/// Distances où [mine] bat [before] : temps strictement meilleur, ou première fois que la
/// distance est atteinte. Valeur = ancien meilleur temps (null la première fois).
///
/// Même règle que `personalRecords` à la date de la sortie : à égalité, la plus ancienne garde
/// le record.
Map<int, double?> brokenRecords(Map<int, double> mine, Map<int, double> before) {
  final targets = mine.keys.toList()..sort();
  return {
    for (final target in targets)
      if (mine[target]! > 0 && mine[target]!.isFinite)
        if (before[target] == null || mine[target]! < before[target]!) target: before[target],
  };
}
