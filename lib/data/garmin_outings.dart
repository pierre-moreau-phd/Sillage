/// Sorties Garmin rangées avant que Sillage lise les chiffres de la montre (S6).
library;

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
  /// Sorties venues de Garmin jamais relues pour les chiffres de la montre, par départ.
  Future<List<StoredOuting>> withoutWatchData() async {
    final rows = await store.db.query(
      'activities',
      columns: const ['id', 'sport', 'start', 'name', 'auto_pause'],
      where: 'source = ? AND watch IS NULL',
      whereArgs: [ActivitySource.garmin],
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

  /// Retient que [id] n'a rien à relire (sortie disparue de Garmin, fichier illisible).
  Future<void> markWatchDataRead(String id) => store.lock.run(
    () => store.db.update('activities', {'watch': '{}'}, where: 'id = ?', whereArgs: [id]),
  );
}
