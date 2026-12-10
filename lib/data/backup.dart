/// Sauvegarde complète dans un fichier `.sillage`, et restauration qui remplace tout.
///
/// Un `.sillage` est un zip :
///
/// - `sillage.json` : format du fichier (1), version du schéma de la base, date (ISO 8601 UTC)
///   et nombre d'activités, par exemple
///   `{"format": 1, "schema": 1, "created": "2026-12-09T10:00:00.000Z", "activities": 42}` ;
/// - `sillage.db` : la base SQLite telle quelle (une sauvegarde d'un schéma plus ancien est
///   migrée à la restauration) ;
/// - `tracks/<id>.trk` : un tracé par activité.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:sqflite/sqflite.dart' show DatabaseFactory;

import 'migrations.dart';
import 'restore_swap.dart';
import 'store.dart';
import 'zip_entry.dart';

/// Version du format `.sillage` écrite par [BackupService.export].
const int backupFormatVersion = 1;

/// Extension des fichiers de sauvegarde.
const String backupExtension = '.sillage';

/// Contenu annoncé d'une sauvegarde (`sillage.json`).
class BackupInfo {
  /// Crée une description.
  const BackupInfo({
    required this.format,
    required this.schema,
    required this.created,
    required this.activities,
  });

  /// Lit `sillage.json`.
  factory BackupInfo.fromJson(Map<String, Object?> json) => BackupInfo(
    format: json['format']! as int,
    schema: json['schema']! as int,
    created: DateTime.parse(json['created']! as String).toUtc(),
    activities: json['activities']! as int,
  );

  /// Version du format `.sillage`.
  final int format;

  /// Version du schéma de la base sauvegardée.
  final int schema;

  /// Date de la sauvegarde, en UTC.
  final DateTime created;

  /// Nombre d'activités.
  final int activities;

  /// Forme JSON.
  Map<String, Object?> toJson() => {
    'format': format,
    'schema': schema,
    'created': created.toUtc().toIso8601String(),
    'activities': activities,
  };
}

/// Sauvegarde et restauration de toutes les données (base et tracés ; pas le journal d'un
/// enregistrement en cours).
class BackupService {
  /// Sauvegardes de [store] ; [onRestored] est appelé après une restauration (pour prévenir
  /// les dépôts).
  BackupService(this.store, {this.onRestored});

  /// Données de l'application.
  final SillageStore store;

  /// Appelé après une restauration réussie.
  final void Function()? onRestored;

  /// Écrit une sauvegarde complète dans [target] (fichier temporaire puis renommage), sous le
  /// verrou des données : aucune synchro ni import n'écrit pendant la copie.
  Future<BackupInfo> export(File target) => store.lock.run(() => _export(target));

  Future<BackupInfo> _export(File target) async {
    final db = store.db;
    // Fait passer le journal WAL éventuel dans le fichier de la base (sans effet sinon).
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    final snapshot = File('${store.root.path}/backup.db.tmp');
    late final BackupInfo info;
    late final List<String> ids;
    // Copie dans une transaction : aucune écriture de l'application pendant la copie.
    await db.transaction((txn) async {
      final rows = await txn.query('activities', columns: ['id']);
      ids = [for (final r in rows) r['id']! as String];
      info = BackupInfo(
        format: backupFormatVersion,
        schema: schemaVersion,
        created: DateTime.now().toUtc(),
        activities: ids.length,
      );
      await store.databaseFile.copy(snapshot.path);
    });
    try {
      await _zipTask(target.path, snapshot.path, store.tracksDir.path, ids, info.toJson());
    } finally {
      if (await snapshot.exists()) await snapshot.delete();
    }
    return info;
  }

  /// Lit la description de la sauvegarde [file] sans rien changer.
  ///
  /// Lève `FormatException` si ce n'est pas une sauvegarde Sillage lisible par cette version.
  Future<BackupInfo> inspect(File file) => _inspectTask(file.path);

  /// Remplace toutes les données par celles de la sauvegarde [file] (après confirmation de
  /// l'utilisateur, à la charge de l'écran).
  ///
  /// Étapes : extraction dans un dossier temporaire, ouverture et migration de la base extraite
  /// (contrôle), puis échange des fichiers base fermée. En cas d'erreur avant l'échange, rien
  /// n'est touché. Lève `FormatException` si la sauvegarde est refusée.
  Future<BackupInfo> restore(File file) => store.lock.run(() async {
    final info = await _restoreFiles(
      store.root,
      file,
      store.factory,
      (swap) => store.replaceFiles(swap.swap),
    );
    onRestored?.call();
    return info;
  });

  /// Restauration de secours, base fermée (elle ne s'ouvre plus, relecture S4 5.3) : la base
  /// illisible est gardée à part (`sillage.db.illisible-<date>`), jamais effacée.
  static Future<BackupInfo> restoreClosed(Directory root, File file, DatabaseFactory factory) =>
      _restoreFiles(root, file, factory, (swap) async {
        final broken = File('${root.path}/${SillageStore.databaseName}');
        if (broken.existsSync()) {
          broken.copySync('${broken.path}.illisible-${DateTime.now().millisecondsSinceEpoch}');
        }
        swap.swap();
      });
}

/// Extrait [file] dans le dossier d'attente, vérifie que sa base s'ouvre, puis [replace] échange
/// les fichiers. En cas d'erreur avant l'échange, rien n'est touché.
Future<BackupInfo> _restoreFiles(
  Directory root,
  File file,
  DatabaseFactory factory,
  Future<void> Function(RestoreSwap swap) replace,
) async {
  final swap = RestoreSwap(root);
  final temp = swap.staging;
  if (await temp.exists()) await temp.delete(recursive: true);
  try {
    final info = await _extractTask(file.path, temp.path);
    try {
      final check = await openSillageDatabase(factory, '${temp.path}/sillage.db');
      await check.rawQuery('SELECT COUNT(*) FROM activities');
      await check.close();
    } on Object {
      throw const FormatException('La base de la sauvegarde est illisible.');
    }
    await replace(swap);
    return info;
  } finally {
    if (await temp.exists()) await temp.delete(recursive: true);
  }
}

final _trackEntry = RegExp(r'^tracks/[0-9a-f]{16}\.trk$');

/// Plafond d'une entrée de sauvegarde (base ou tracé) : bien au-delà d'une vraie base, il
/// arrête un zip piégé avant qu'il ne remplisse le disque (relecture S4 2.3).
const maxBackupEntryBytes = 1024 * 1024 * 1024;

/// Écrit le zip dans un autre isolat (fermeture de premier niveau, données transmissibles).
Future<void> _zipTask(
  String target,
  String database,
  String tracks,
  List<String> ids,
  Map<String, Object?> info,
) => Isolate.run(() {
  final temp = '$target.tmp';
  final zip = ZipFileEncoder()..create(temp);
  zip.addArchiveFile(ArchiveFile.string('sillage.json', jsonEncode(info)));
  zip.addFileSync(File(database), 'sillage.db');
  for (final id in ids) {
    final track = File('$tracks/$id.trk');
    if (track.existsSync()) zip.addFileSync(track, 'tracks/$id.trk');
  }
  zip.closeSync();
  File(temp).renameSync(target);
});

/// Lit et vérifie `sillage.json` d'une sauvegarde, dans un autre isolat.
Future<BackupInfo> _inspectTask(String path) => Isolate.run(() {
  final input = InputFileStream(path);
  try {
    return _checkedInfo(ZipDecoder().decodeStream(input));
  } on ArchiveException {
    throw const FormatException(_notABackup);
  } finally {
    input.closeSync();
  }
});

const _notABackup = "Ce fichier n'est pas une sauvegarde Sillage lisible.";

BackupInfo _checkedInfo(Archive archive) {
  final entry = archive.findFile('sillage.json');
  final bytes = entry?.readBytes();
  if (bytes == null || archive.findFile('sillage.db') == null) {
    throw const FormatException(_notABackup);
  }
  final BackupInfo info;
  try {
    info = BackupInfo.fromJson(jsonDecode(utf8.decode(bytes)) as Map<String, Object?>);
  } on Object {
    throw const FormatException('Description de la sauvegarde illisible.');
  }
  if (info.format > backupFormatVersion || info.schema > schemaVersion) {
    throw const FormatException(
      "Sauvegarde faite par une version plus récente de Sillage : mets l'application à jour.",
    );
  }
  return info;
}

/// Extrait base et tracés dans [dir], dans un autre isolat ; ignore toute autre entrée (dont les
/// chemins suspects).
Future<BackupInfo> _extractTask(String path, String dir) => Isolate.run(() {
  final input = InputFileStream(path);
  try {
    final archive = ZipDecoder().decodeStream(input);
    final info = _checkedInfo(archive);
    Directory('$dir/tracks').createSync(recursive: true);
    for (final entry in archive) {
      if (!entry.isFile) continue;
      if (entry.name == 'sillage.db' || _trackEntry.hasMatch(entry.name)) {
        if (!writeZipEntry(entry, '$dir/${entry.name}', maxBackupEntryBytes)) {
          throw const FormatException('Une entrée de la sauvegarde est anormalement grosse.');
        }
      }
    }
    return info;
  } on ArchiveException {
    throw const FormatException(_notABackup);
  } finally {
    input.closeSync();
  }
});
