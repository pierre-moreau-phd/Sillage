/// Emplacement des données de Sillage : base SQLite, tracés, journal d'enregistrement.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../domain/domain.dart';
import 'data_lock.dart';
import 'migrations.dart';
import 'restore_swap.dart';
import 'track_codec.dart';

/// Vrai si [id] a la forme d'un identifiant Sillage (16 caractères hexadécimaux minuscules).
///
/// Protège les chemins `tracks/<id>.trk` (un identifiant venu d'une sauvegarde est vérifié).
bool isValidId(String id) => RegExp(r'^[0-9a-f]{16}$').hasMatch(id);

/// Dossier racine des données et base ouverte.
///
/// Contenu de [root] : `sillage.db` (base), `tracks/` (un fichier `.trk` par activité),
/// `recording.journal` (enregistrement en cours, voir `lib/record/`).
class SillageStore {
  SillageStore._(this.root, this._factory, this._db);

  /// Nom du fichier de la base.
  static const databaseName = 'sillage.db';

  /// Ouvre la base de [root] (créée et migrée au besoin) ; [factory] : celle de sqflite par
  /// défaut, une autre dans les tests (`sqflite_common_ffi`). Termine ou annule d'abord une
  /// restauration interrompue (`RestoreSwap.recover`).
  static Future<SillageStore> open(Directory root, {DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    RestoreSwap(root).recover();
    await Directory('${root.path}/tracks').create(recursive: true);
    final db = await openSillageDatabase(f, '${root.path}/$databaseName');
    return SillageStore._(root, f, db);
  }

  /// Dossier racine.
  final Directory root;

  final DatabaseFactory _factory;
  Database _db;

  /// Base ouverte (change après une restauration : toujours la relire ici).
  Database get db => _db;

  /// Fabrique de bases (pour ouvrir une base de sauvegarde à part).
  DatabaseFactory get factory => _factory;

  /// Fichier de la base.
  File get databaseFile => File('${root.path}/$databaseName');

  /// Dossier des tracés.
  Directory get tracksDir => Directory('${root.path}/tracks');

  /// Journal de l'enregistrement en cours.
  File get journalFile => File('${root.path}/recording.journal');

  /// Tracés des activités.
  late final TrackStore tracks = TrackStore(tracksDir);

  /// Verrou commun : restauration, sauvegarde, import, synchro Garmin et écritures
  /// d'activités ne se croisent pas (voir `DataLock`).
  final DataLock lock = DataLock();

  /// Ferme la base.
  Future<void> close() => _db.close();

  /// Ferme la base, exécute [swap] (remplacement des fichiers), puis la rouvre, même en cas
  /// d'erreur dans [swap].
  Future<void> replaceFiles(void Function() swap) async {
    await _db.close();
    try {
      swap();
    } finally {
      await tracksDir.create(recursive: true);
      _db = await openSillageDatabase(_factory, databaseFile.path);
    }
  }
}

/// Tracés des activités, un fichier `<id>.trk` par activité (format : `track_codec.dart`).
///
/// Entrées-sorties synchrones : les opérations asynchrones de `dart:io` partagent 32 ports
/// avec les recherches DNS (tuiles de carte) ; sans Internet, celles-ci les occupent plusieurs
/// minutes et un tracé ne s'écrivait plus (voir `OsmTiles`). Un tracé fait quelques centaines
/// de kilo-octets au plus : l'attente reste brève.
class TrackStore {
  /// Tracés rangés dans [dir].
  TrackStore(this.dir);

  /// Dossier des tracés.
  final Directory dir;

  /// Fichier du tracé de l'activité [id].
  File file(String id) {
    if (!isValidId(id)) throw ArgumentError.value(id, 'id', 'Identifiant invalide');
    return File('${dir.path}/$id.trk');
  }

  /// Écrit le tracé [bytes] de [id] de façon atomique : fichier temporaire écrit et vidé sur
  /// disque, puis renommé (un arrêt brutal laisse l'ancien fichier ou le nouveau, jamais un
  /// mélange).
  Future<void> write(String id, Uint8List bytes) async {
    final target = file(id);
    final temp = File('${target.path}.tmp');
    temp.writeAsBytesSync(bytes, flush: true);
    temp.renameSync(target.path);
  }

  /// Lit les points de [id] ; `FileSystemException` si le fichier manque.
  Future<List<TrackPoint>> read(String id) async => decodeTrack(file(id).readAsBytesSync());

  /// Supprime le tracé de [id] s'il existe.
  Future<void> delete(String id) async {
    final f = file(id);
    if (f.existsSync()) f.deleteSync();
  }
}
