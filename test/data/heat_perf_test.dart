// Critère 6 : carte de chaleur de 1 000 activités en moins de 2 s, de bout en bout côté données
// (requête, lecture et décodage des 1 000 tracés sur disque dans un isolat, grille du domaine),
// plus la préparation du dessin (somme des sports, cases). Tag `perf`.
@Tags(['perf'])
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/progress_data.dart';
import 'package:sillage/data/rows.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/data/track_codec.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/heat/heat_layer.dart';

import '../support/fake_files.dart';

/// Points par activité : une heure à 1 Hz (une sortie moyenne est plus courte).
const _points = 3600;

/// Écrit [count] activités (70 % de course à 3 m/s, 30 % de vélo à 7 m/s), chacune une marche
/// aléatoire d'une heure partie d'un point tiré dans un carré de 20 km autour de Paris.
Future<void> _fill(SillageStore store, int count) async {
  final rng = math.Random(20261209);
  final t0 = DateTime.utc(2025, 1, 1, 7);
  final rows = <Map<String, Object?>>[];
  for (var k = 0; k < count; k++) {
    final sport = k % 10 < 7 ? Sport.run : Sport.ride;
    final speed = sport == Sport.run ? 3.0 : 7.0;
    var lat = 48.8566 + (rng.nextDouble() - 0.5) * 0.18;
    var lon = 2.3522 + (rng.nextDouble() - 0.5) * 0.27;
    var heading = rng.nextDouble() * 2 * math.pi;
    final start = t0.add(Duration(hours: 12 * k));
    final points = <TrackPoint>[];
    for (var i = 0; i < _points; i++) {
      heading += (rng.nextDouble() - 0.5) * 0.15;
      lat += speed * math.cos(heading) / 111320;
      lon += speed * math.sin(heading) / (111320 * math.cos(lat * math.pi / 180));
      points.add(
        TrackPoint(
          time: start.add(Duration(seconds: i)),
          lat: lat,
          lon: lon,
          ele: 40 + 10 * math.sin(i / 300),
          accuracy: 4,
        ),
      );
    }
    final a = Activity(
      id: newId(),
      sport: sport,
      name: 'Sortie $k',
      start: start,
      points: points,
      source: ActivitySource.record,
    );
    await store.tracks.write(a.id, encodeTrack(points));
    final stats = ActivityStats(
      distance: speed * _points,
      elapsed: _points.toDouble(),
      moving: _points.toDouble(),
      avgSpeed: speed,
      maxSpeed: speed,
    );
    rows.add(activityRow(a, stats));
  }
  final batch = store.db.batch();
  for (final r in rows) {
    batch.insert('activities', r);
  }
  await batch.commit(noResult: true);
}

void main() {
  late SillageStore store;

  setUp(() async => store = await openTestStore());
  tearDown(() => closeTestStore(store));

  test(
    'carte de chaleur : 1 000 activités d’une heure en moins de 2 s',
    () async {
      await _fill(store, 1000);
      final bytes = store.tracksDir.listSync().whereType<File>().fold(
        0,
        (sum, f) => sum + f.lengthSync(),
      );

      final clock = Stopwatch()..start();
      final grids = await ProgressData(store).heat();
      final data = clock.elapsedMilliseconds;
      final all = HeatCells.of(grids.values);
      final run = HeatCells.of([grids[Sport.run]!]);
      clock.stop();

      stdout.writeln(
        'Chaleur : 1000 activités, ${1000 * _points} points, ${bytes ~/ 1024} Kio de tracés ; '
        'données $data ms, total ${clock.elapsedMilliseconds} ms ; '
        '${all.length} cases (course seule ${run.length}), max ${all.max}',
      );
      expect(clock.elapsedMilliseconds, lessThan(2000));
      expect(all.length, greaterThan(run.length));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
