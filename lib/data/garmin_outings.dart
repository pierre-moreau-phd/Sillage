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
    this.reader = 0,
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

  /// Version de lecture (`watchReaderVersion`) de son fichier ; 0 avant la distance de la montre.
  final int reader;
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
      columns: const ['id', 'sport', 'start', 'name', 'auto_pause', 'watch'],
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
          reader: watchFromRow(r)?.reader ?? 0,
        ),
    ];
  }

  /// Ajoute à la sortie [id] les chiffres du résumé Garmin, sans relire son fichier : seul le
  /// dénivelé de ses statistiques change.
  Future<void> addSummary(String id, SummaryFigures summary) => store.lock.run(() async {
    final rows = await store.db.query(
      'activities',
      columns: const ['watch', 'stats'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return;
    final stats = statsFromRow(
      rows.first,
    ).withElevation(gain: summary.ascent, loss: summary.descent);
    final watch = (watchFromRow(rows.first) ?? const WatchData()).copyWith(
      summary: summary,
      reader: watchReaderVersion,
    );
    await store.db.update(
      'activities',
      {
        'stats': jsonEncode(stats.toJson()),
        'elevation_gain': stats.elevationGain,
        'watch': jsonEncode(watch.toJson()),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  });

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
