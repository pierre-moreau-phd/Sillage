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
    final rows = await store.db.rawQuery(
      'SELECT id, CASE WHEN b > 0 AND e > b THEN substr(stats, b, e - b) END AS best '
      'FROM (SELECT id, stats, instr(stats, ?) AS b, instr(stats, ?) AS e '
      'FROM activities WHERE sport = ? AND start < ?)',
      ['"bestEfforts":', '"elevationProfile":', sport.name, toMillis(before)],
    );
    final best = <int, double>{};
    for (final r in rows) {
      final efforts = _parse(r['best'] as String?) ?? await _full(r['id']! as String);
      for (final MapEntry(key: target, value: seconds) in efforts.entries) {
        if (!seconds.isFinite || seconds <= 0) continue;
        final current = best[target];
        if (current == null || seconds < current) best[target] = seconds;
      }
    }
    return best;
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
