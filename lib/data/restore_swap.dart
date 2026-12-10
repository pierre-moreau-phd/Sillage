/// Échange des fichiers d'une restauration, repris ou annulé proprement après un arrêt
/// brutal (S5, relecture S4 1.3).
library;

import 'dart:io';

/// Échange de la base et des tracés de [root] contre ceux de [root]`/restore.tmp`, base fermée.
///
/// Un marqueur `restore.swap` suit l'échange : `begin` pendant les renommages, `commit` une
/// fois les nouveaux fichiers en place. Les anciens fichiers sont mis de côté (`sillage.db.old`,
/// `tracks.old`), jamais effacés avant `commit`. [recover] termine ou annule un échange
/// interrompu ; sans marqueur, il ne touche à rien.
class RestoreSwap {
  /// Échange dans [root].
  RestoreSwap(this.root);

  /// Dossier des données.
  final Directory root;

  /// Nom de la base (comme `SillageStore.databaseName`).
  static const databaseName = 'sillage.db';

  /// Compagnons de la base que SQLite peut laisser à côté d'elle.
  static const _companions = ['', '-wal', '-shm', '-journal'];

  String get _db => '${root.path}/$databaseName';
  String get _tracks => '${root.path}/tracks';
  String get _oldTracks => '${root.path}/tracks.old';

  /// Dossier d'extraction de la sauvegarde.
  Directory get staging => Directory('${root.path}/restore.tmp');

  /// Marqueur de l'échange en cours.
  File get marker => File('${root.path}/restore.swap');

  /// Échange : met de côté l'ancienne base et les anciens tracés, puis met en place ceux de
  /// [staging]. En cas d'erreur, remet tout comme avant et relance l'erreur.
  void swap() {
    _setAside();
    _set('begin');
    try {
      for (final c in _companions) {
        _move('$_db$c', '$_db.old$c');
      }
      _moveDir(_tracks, _oldTracks);
      _moveDir('${staging.path}/tracks', _tracks);
      File('${staging.path}/$databaseName').renameSync(_db);
      _set('commit');
    } on Object {
      _rollBack();
      rethrow;
    }
    _cleanUp();
  }

  /// Au lancement, avant d'ouvrir la base : termine un échange validé (`commit` : les anciens
  /// fichiers sont effacés), annule un échange interrompu (`begin` : les anciens fichiers
  /// reprennent leur place). Sans marqueur, ne touche à rien ; un ancien `tracks.old` laissé
  /// par une version précédente est seulement renommé à part, pour ne jamais l'effacer.
  void recover() {
    if (!marker.existsSync()) {
      _setAside();
      return;
    }
    final state = marker.readAsStringSync().trim();
    if (state == 'commit') {
      _cleanUp();
    } else {
      _rollBack();
    }
  }

  /// Remet les anciens fichiers en place (ceux de la sauvegarde restent dans le fichier
  /// `.sillage` : leur copie peut partir).
  void _rollBack() {
    if (File('$_db.old').existsSync()) {
      for (final c in _companions) {
        final f = File('$_db$c');
        if (f.existsSync()) f.deleteSync();
        _move('$_db.old$c', '$_db$c');
      }
    }
    if (Directory(_oldTracks).existsSync()) {
      final current = Directory(_tracks);
      if (current.existsSync()) current.deleteSync(recursive: true);
      _moveDir(_oldTracks, _tracks);
    }
    _finish();
  }

  /// Met à part (sans l'effacer) un ancien `tracks.old` ou `sillage.db.old` sans marqueur.
  void _setAside() {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    _moveDir(_oldTracks, '$_oldTracks-$stamp');
    for (final c in _companions) {
      _move('$_db.old$c', '$_db.old-$stamp$c');
    }
  }

  void _cleanUp() {
    for (final c in _companions) {
      final f = File('$_db.old$c');
      if (f.existsSync()) f.deleteSync();
    }
    final old = Directory(_oldTracks);
    if (old.existsSync()) old.deleteSync(recursive: true);
    _finish();
  }

  void _finish() {
    if (staging.existsSync()) staging.deleteSync(recursive: true);
    if (marker.existsSync()) marker.deleteSync();
  }

  void _set(String state) {
    final temp = File('${marker.path}.tmp')..writeAsStringSync(state, flush: true);
    temp.renameSync(marker.path);
  }

  static void _move(String from, String to) {
    final f = File(from);
    if (f.existsSync()) f.renameSync(to);
  }

  static void _moveDir(String from, String to) {
    final d = Directory(from);
    if (d.existsSync()) d.renameSync(to);
  }
}
