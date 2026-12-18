/// Schéma SQLite de Sillage et ses migrations numérotées.
///
/// Règle : on n'édite jamais une migration publiée ; on en ajoute une à la fin. Le numéro de
/// version de la base (`PRAGMA user_version`) est le nombre de migrations appliquées.
library;

import 'package:sqflite/sqflite.dart';

/// Migrations, dans l'ordre : la n-ième (à partir de 1) fait passer la base de n − 1 à n.
const List<List<String>> migrations = [
  // 1 — schéma initial (S2).
  [
    // Une ligne par activité : résumé (ce que la liste affiche) et statistiques en JSON.
    // `start` en ms depuis 1970 UTC ; `pauses` en JSON [[débutMs, finMs], …].
    '''
    CREATE TABLE activities (
      id TEXT PRIMARY KEY,
      sport TEXT NOT NULL,
      name TEXT NOT NULL,
      start INTEGER NOT NULL,
      source TEXT NOT NULL,
      pauses TEXT NOT NULL,
      distance REAL NOT NULL,
      moving REAL NOT NULL,
      elevation_gain REAL,
      avg_speed REAL NOT NULL,
      point_count INTEGER NOT NULL,
      stats TEXT NOT NULL
    )''',
    'CREATE INDEX activities_start ON activities (start)',
    'CREATE INDEX activities_sport_start ON activities (sport, start)',
    // Segments : tracé en JSON [[lat, lon], …].
    '''
    CREATE TABLE segments (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      sport TEXT NOT NULL,
      length REAL NOT NULL,
      path TEXT NOT NULL,
      created INTEGER NOT NULL
    )''',
    // Passages : supprimés avec leur segment ou leur activité.
    '''
    CREATE TABLE segment_efforts (
      segment_id TEXT NOT NULL REFERENCES segments (id) ON DELETE CASCADE,
      activity_id TEXT NOT NULL REFERENCES activities (id) ON DELETE CASCADE,
      start_index INTEGER NOT NULL,
      end_index INTEGER NOT NULL,
      start INTEGER NOT NULL,
      seconds REAL NOT NULL,
      PRIMARY KEY (segment_id, activity_id, start_index)
    )''',
    'CREATE INDEX segment_efforts_activity ON segment_efforts (activity_id)',
    // Réglages : clé → valeur texte.
    'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  ],
  // 2 — pause automatique de chaque activité (S5) : celle de l'enregistrement (journal) ou du
  // réglage au moment de l'import ; null pour les activités rangées avant (inconnue).
  ['ALTER TABLE activities ADD COLUMN auto_pause INTEGER'],
  // 3 — statistiques détaillées (S6) : chiffres de la montre en JSON (null : fichier jamais relu
  // pour eux), cardio moyen et cadence moyenne pour les tendances. Le cardio des sorties déjà
  // rangées est tiré de leurs statistiques (trois caractères : « 145 », « 98, » ou « nul »).
  [
    'ALTER TABLE activities ADD COLUMN watch TEXT',
    'ALTER TABLE activities ADD COLUMN avg_hr INTEGER',
    'ALTER TABLE activities ADD COLUMN avg_cadence INTEGER',
    '''
    UPDATE activities
    SET avg_hr = NULLIF(CAST(substr(stats, instr(stats, '"avgHr":') + 8, 3) AS INTEGER), 0)
    WHERE instr(stats, '"avgHr":') > 0''',
  ],
];

/// Base faite par une version plus récente de Sillage : cette version ne sait pas la lire.
class NewerDataException implements Exception {
  /// Crée l'erreur : base au schéma [found], application au schéma [supported].
  const NewerDataException(this.found, this.supported);

  /// Schéma de la base.
  final int found;

  /// Schéma de cette application.
  final int supported;

  @override
  String toString() => 'NewerDataException($found > $supported)';
}

/// Version du schéma attendue par cette version de l'application.
int get schemaVersion => migrations.length;

/// Ouvre (ou crée) la base [path] et applique les migrations manquantes.
///
/// Une base d'un schéma plus récent que [schemaVersion] est refusée ([NewerDataException]).
Future<Database> openSillageDatabase(DatabaseFactory factory, String path) {
  return factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: schemaVersion,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) => _migrate(db, 0, version),
      onUpgrade: _migrate,
      onDowngrade: (db, from, to) => throw NewerDataException(from, to),
    ),
  );
}

Future<void> _migrate(Database db, int from, int to) async {
  for (var version = from + 1; version <= to; version++) {
    for (final sql in migrations[version - 1]) {
      await db.execute(sql);
    }
  }
}
