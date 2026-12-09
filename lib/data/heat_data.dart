/// Carte de chaleur : grilles du domaine sur tous les tracés rangés.
library;

import 'dart:io';

import '../domain/domain.dart';
import 'prepare.dart';
import 'store.dart';
import 'track_codec.dart';

/// Niveau de zoom de la grille de chaleur : tuiles de niveau 18, environ 100 m de côté à
/// Paris (153 m à l'équateur, fois le cosinus de la latitude).
const int heatZoom = 18;

/// Carte de chaleur, lue sur toutes les activités.
class HeatData {
  /// Lectures sur [store] ; [worker] remplaçable dans les tests.
  HeatData(this.store, {Worker worker = runInIsolate}) : _worker = worker;

  /// Données de l'application.
  final SillageStore store;

  final Worker _worker;

  /// Grilles de chaleur de toutes les activités, une par sport présent (`buildHeat` au niveau
  /// [zoom]).
  ///
  /// Tracés lus et décodés un par un dans un autre isolat : l'interface reste fluide et la
  /// mémoire ne tient qu'un tracé à la fois. Un tracé illisible est ignoré.
  Future<Map<Sport, HeatGrid>> grids({int zoom = heatZoom}) async {
    final rows = await store.db.query('activities', columns: ['id', 'sport'], orderBy: 'start');
    final jobs = [
      for (final r in rows)
        (sport: r['sport']! as String, path: store.tracks.file(r['id']! as String).path),
    ];
    return _heatTask(_worker, jobs, zoom);
  }
}

/// Calcul des grilles hors de toute instance (fermeture transmissible à un isolat).
Future<Map<Sport, HeatGrid>> _heatTask(
  Worker worker,
  List<({String sport, String path})> jobs,
  int zoom,
) => worker(() {
  Iterable<List<(double, double)>> tracks(String sport) sync* {
    for (final job in jobs) {
      if (job.sport != sport) continue;
      try {
        yield decodeTrackPath(File(job.path).readAsBytesSync());
      } on FileSystemException {
        continue;
      } on FormatException {
        continue;
      }
    }
  }

  return {
    for (final sport in Sport.values)
      if (jobs.any((j) => j.sport == sport.name)) sport: buildHeat(tracks(sport.name), zoom: zoom),
  };
});
