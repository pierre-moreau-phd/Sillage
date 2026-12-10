/// Réglages : dernier sport choisi, pause automatique, et toute clé simple.
library;

import 'dart:async';

import '../domain/domain.dart';
import 'store.dart';

/// Lecture et écriture de valeurs texte par clé.
abstract interface class KeyValueStore {
  /// Valeur de [key], ou null.
  Future<String?> read(String key);

  /// Range [value] sous [key].
  Future<void> write(String key, String value);
}

/// [KeyValueStore] sur la table `settings`.
class SqlKeyValueStore implements KeyValueStore {
  /// Réglages rangés dans la base de [store].
  SqlKeyValueStore(this.store);

  /// Données de l'application.
  final SillageStore store;

  @override
  Future<String?> read(String key) async {
    final rows = await store.db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value']! as String;
  }

  @override
  Future<void> write(String key, String value) => store.db.rawInsert(
    'INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)',
    [key, value],
  );
}

/// [KeyValueStore] en mémoire (tests).
class MemoryKeyValueStore implements KeyValueStore {
  /// Valeurs actuelles.
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Réglages typés de Sillage.
class SettingsRepository {
  /// Réglages lus et écrits dans [kv].
  SettingsRepository(this.kv);

  /// Clé du dernier sport choisi.
  static const lastSportKey = 'last_sport';

  /// Clé de la pause automatique (`1` ou `0`).
  static const autoPauseKey = 'auto_pause';

  /// Stockage des valeurs.
  final KeyValueStore kv;

  final _changes = StreamController<void>.broadcast();

  /// Un événement à chaque réglage modifié.
  Stream<void> get changes => _changes.stream;

  /// Dernier sport choisi à l'écran Enregistrer ; null au premier lancement.
  Future<Sport?> lastSport() async {
    final name = await kv.read(lastSportKey);
    return Sport.values.where((s) => s.name == name).firstOrNull;
  }

  /// Retient [sport] comme dernier sport choisi.
  Future<void> setLastSport(Sport sport) => _write(lastSportKey, sport.name);

  /// Pause automatique active (vrai par défaut).
  Future<bool> autoPause() async => (await kv.read(autoPauseKey)) != '0';

  /// Active ou coupe la pause automatique (prise en compte à la prochaine sortie).
  Future<void> setAutoPause(bool on) => _write(autoPauseKey, on ? '1' : '0');

  /// Signale des réglages changés d'un coup (restauration d'une sauvegarde).
  void notifyChanged() => _changes.add(null);

  Future<void> _write(String key, String value) async {
    await kv.write(key, value);
    _changes.add(null);
  }
}
