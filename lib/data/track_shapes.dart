/// Formes des tracés (pastilles de la liste, aperçu de la carte de chaleur), gardées en mémoire.
library;

import 'dart:io';

import '../domain/domain.dart';
import 'prepare.dart';
import 'store.dart';
import 'track_codec.dart';

/// Lit les tracés une seule fois, hors du fil de l'interface.
class TrackShapes {
  /// Formes des tracés de [store] ; [worker] remplaçable dans les tests.
  TrackShapes(this.store, {Worker worker = runInIsolate}) : _worker = worker;

  /// Données de l'application.
  final SillageStore store;

  final Worker _worker;
  final _known = <String, TrackShape?>{};

  /// Formes des activités [ids], dans cet ordre ; un tracé illisible est omis.
  ///
  /// Seuls les tracés pas encore vus sont lus, tous dans le même isolat.
  Future<Map<String, TrackShape>> of(List<String> ids) async {
    final missing = [
      for (final id in ids)
        if (!_known.containsKey(id)) (id: id, path: store.tracks.file(id).path),
    ];
    if (missing.isNotEmpty) _known.addAll(await _shapesTask(_worker, missing));
    return {for (final id in ids) id: ?_known[id]};
  }

  /// Oublie tout : les tracés ont changé (restauration d'une sauvegarde).
  void clear() => _known.clear();
}

/// Calcul hors de toute instance (fermeture transmissible à un isolat).
Future<Map<String, TrackShape?>> _shapesTask(
  Worker worker,
  List<({String id, String path})> jobs,
) => worker(() {
  TrackShape? read(String path) {
    try {
      return shapeOf(decodeTrackPath(File(path).readAsBytesSync()));
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  return {for (final job in jobs) job.id: read(job.path)};
});
