/// Lectures groupées de l'onglet Progrès : records personnels et carte de chaleur.
library;

import 'dart:convert';
import 'dart:io';

import '../domain/domain.dart';
import 'prepare.dart';
import 'rows.dart';
import 'store.dart';
import 'track_codec.dart';

/// Niveau de zoom de la grille de chaleur : tuiles de niveau 18, environ 100 m de côté à
/// Paris (153 m à l'équateur, fois le cosinus de la latitude).
const int heatZoom = 18;

/// Records et carte de chaleur, lus sur toutes les activités.
class ProgressData {
  /// Lectures sur [store] ; [worker] remplaçable dans les tests.
  ProgressData(this.store, {Worker worker = runInIsolate}) : _worker = worker;

  /// Données de l'application.
  final SillageStore store;

  final Worker _worker;

  /// Records personnels par sport et par distance (`personalRecords` du domaine), d'après les
  /// meilleurs efforts rangés avec chaque activité.
  ///
  /// Seul l'objet `bestEfforts` est lu, découpé par SQLite dans la colonne `stats` : les
  /// statistiques complètes (profils de 300 points) pèsent des dizaines de kilo-octets par
  /// activité, trop pour en lire 1 000 à chaque ouverture.
  Future<List<PersonalRecord>> records() async {
    final rows = await store.db.rawQuery(_bestEffortsSql);
    final all = <(Activity, ActivityStats)>[];
    for (final r in rows) {
      final text = r['best'] as String?;
      if (text == null || text.isEmpty) continue;
      final best = <int, double>{};
      try {
        final json = jsonDecode(text) as Map<String, Object?>;
        for (final MapEntry(:key, :value) in json.entries) {
          final target = int.tryParse(key);
          if (target != null && value is num) best[target] = value.toDouble();
        }
      } on FormatException {
        continue;
      }
      // `personalRecords` ne lit que le sport, l'identifiant, le départ et `bestEfforts` :
      // activité sans tracé et statistiques réduites à ces efforts, jamais affichées.
      all.add((
        Activity(
          id: r['id']! as String,
          sport: Sport.values.byName(r['sport']! as String),
          name: '',
          start: fromMillis(r['start']),
          points: const [],
          source: '',
        ),
        ActivityStats(
          distance: 0,
          elapsed: 0,
          moving: 0,
          avgSpeed: 0,
          maxSpeed: 0,
          bestEfforts: best,
        ),
      ));
    }
    return personalRecords(all);
  }

  /// Grilles de chaleur de toutes les activités, une par sport présent (`buildHeat` au niveau
  /// [zoom]).
  ///
  /// Tracés lus et décodés un par un dans un autre isolat : l'interface reste fluide et la
  /// mémoire ne tient qu'un tracé à la fois. Un tracé illisible est ignoré.
  Future<Map<Sport, HeatGrid>> heat({int zoom = heatZoom}) async {
    final rows = await store.db.query('activities', columns: ['id', 'sport'], orderBy: 'start');
    final jobs = [
      for (final r in rows)
        (sport: r['sport']! as String, path: store.tracks.file(r['id']! as String).path),
    ];
    return _heatTask(_worker, jobs, zoom);
  }
}

/// Découpe l'objet `"bestEfforts":{…}` du JSON des statistiques (écrit par `jsonEncode`, sans
/// espace ; les clés et valeurs de cet objet ne contiennent pas d'accolade).
const _bestEffortsSql = '''
SELECT id, sport, start, substr(tail, 1, instr(tail, '}')) AS best
FROM (
  SELECT id, sport, start,
    CASE WHEN instr(stats, '"bestEfforts":') > 0
      THEN substr(stats, instr(stats, '"bestEfforts":') + 14) END AS tail
  FROM activities
)''';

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
