/// Description d'une sauvegarde `.sillage` et raisons d'un refus (voir `backup.dart`).
library;

/// Version du format `.sillage` écrite par `BackupService.export`.
const int backupFormatVersion = 1;

/// Extension des fichiers de sauvegarde.
const String backupExtension = '.sillage';

/// Pourquoi une sauvegarde est refusée (le texte affiché vient des ARB, relecture S4 6.1).
enum BackupError {
  /// Pas un zip, ou un zip sans `sillage.json` et `sillage.db`.
  notBackup,

  /// `sillage.json` illisible.
  badDescription,

  /// Faite par une version plus récente de Sillage (format ou schéma).
  tooRecent,

  /// La base de la sauvegarde ne s'ouvre pas.
  badDatabase,

  /// Une entrée dépasse `maxBackupEntryBytes` (zip piégé).
  entryTooLarge,
}

/// Sauvegarde refusée ; rien n'a été touché.
class BackupException implements Exception {
  /// Crée le refus.
  const BackupException(this.error);

  /// Raison.
  final BackupError error;

  @override
  String toString() => 'BackupException(${error.name})';
}

/// Contenu d'une sauvegarde : `sillage.json`, plus le nombre de tracés compté dans le zip.
class BackupInfo {
  /// Crée une description.
  const BackupInfo({
    required this.format,
    required this.schema,
    required this.created,
    required this.activities,
    this.tracks,
  });

  /// Lit `sillage.json` ; [tracks] : tracés comptés dans le zip.
  factory BackupInfo.fromJson(Map<String, Object?> json, {int? tracks}) => BackupInfo(
    format: json['format']! as int,
    schema: json['schema']! as int,
    created: DateTime.parse(json['created']! as String).toUtc(),
    activities: json['activities']! as int,
    tracks: tracks,
  );

  /// Version du format `.sillage`.
  final int format;

  /// Version du schéma de la base sauvegardée.
  final int schema;

  /// Date de la sauvegarde, en UTC.
  final DateTime created;

  /// Nombre d'activités.
  final int activities;

  /// Tracés présents dans le zip (pas écrit dans `sillage.json`) ; null s'ils n'ont pas été
  /// comptés.
  final int? tracks;

  /// Activités dont le tracé manque (relecture S4 1.8) : elles seront restaurées, mais leur
  /// détail dira « Tracé illisible ».
  int get missingTracks => tracks == null || tracks! >= activities ? 0 : activities - tracks!;

  /// Forme JSON.
  Map<String, Object?> toJson() => {
    'format': format,
    'schema': schema,
    'created': created.toUtc().toIso8601String(),
    'activities': activities,
  };
}
