/// Sorties Garmin rangées : celles qu'une version plus ancienne a lues, à relire (S6, S7).
library;

import 'dart:convert';

import '../domain/domain.dart';
import 'activity_repository.dart';
import 'rows.dart';

/// Ce qu'il faut garder d'une sortie rangée quand on relit son fichier.
class StoredOuting {
  /// Crée une référence.
  const StoredOuting({
    required this.id,
    required this.sport,
    required this.start,
    required this.name,
    this.autoPause,
  });

  /// Identifiant dans Sillage.
  final String id;

  /// Sport (peut-être corrigé depuis l'import).
  final Sport sport;

  /// Départ, en UTC.
  final DateTime start;

  /// Nom (peut-être changé depuis l'import).
  final String name;

  /// Pause automatique de ses statistiques ; null si elle n'a pas été retenue.
  final bool? autoPause;
}

/// Sorties à compléter.
extension GarminOutings on ActivityRepository {
  /// Sorties venues de Garmin lues par une version d'avant [watchReaderVersion], par départ.
  Future<List<StoredOuting>> toReread() => _outings(
    'source = ? AND (watch IS NULL OR instr(watch, ?) = 0)',
    [ActivitySource.garmin, '"reader":$watchReaderVersion'],
  );

  /// Toutes les sorties venues de Garmin, par départ.
  Future<List<StoredOuting>> garminOutings() => _outings('source = ?', [ActivitySource.garmin]);

  Future<List<StoredOuting>> _outings(String where, List<Object> args) async {
    final rows = await store.db.query(
      'activities',
      columns: const ['id', 'sport', 'start', 'name', 'auto_pause'],
      where: where,
      whereArgs: args,
      orderBy: 'start',
    );
    return [
      for (final r in rows)
        StoredOuting(
          id: r['id']! as String,
          sport: Sport.values.byName(r['sport']! as String),
          start: fromMillis(r['start']),
          name: r['name']! as String,
          autoPause: switch (r['auto_pause']) {
            final int v => v == 1,
            _ => null,
          },
        ),
    ];
  }

  /// Retient que [id] n'a rien à relire (sortie disparue de Garmin, fichier illisible) ; ses
  /// chiffres de la montre restent.
  Future<void> markRead(String id) => store.lock.run(() async {
    final rows = await store.db.query(
      'activities',
      columns: const ['watch'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return;
    final watch = watchFromRow(rows.first) ?? const WatchData();
    await store.db.update(
      'activities',
      {'watch': jsonEncode(watch.copyWith(reader: watchReaderVersion).toJson())},
      where: 'id = ?',
      whereArgs: [id],
    );
  });
}
