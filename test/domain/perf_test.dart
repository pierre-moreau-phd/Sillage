// Mesures de vitesse (tag `perf`). Rapides : incluses par défaut ; les écarter avec
// `flutter test --exclude-tags perf` sur une machine chargée.
@Tags(['perf'])
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

void main() {
  test('carte de chaleur : 1 000 activités d\'environ 5 km en moins de 2 s', () {
    final loop = gpxFixture('course_boucle_5km.gpx').points;
    final rng = math.Random(20261209);
    // 1 000 boucles décalées au hasard de ±3 km : environ 1,5 million de points.
    final tracks = [
      for (var k = 0; k < 1000; k++)
        () {
          final dLat = northDegrees(rng.nextDouble() * 6000 - 3000);
          final dLon = eastDegrees(rng.nextDouble() * 6000 - 3000);
          return [for (final p in loop) (p.lat + dLat, p.lon + dLon)];
        }(),
    ];
    final sw = Stopwatch()..start();
    final grid = buildHeat(tracks);
    sw.stop();
    stdout.writeln(
      'Chaleur : ${tracks.length} activités, ${tracks.length * loop.length} points, '
      '${grid.counts.length} cellules, max ${grid.max} : ${sw.elapsedMilliseconds} ms',
    );
    expect(sw.elapsedMilliseconds, lessThan(2000));
    expect(grid.max, greaterThan(1));
  });

  test('LiveTracker : 10 800 points (3 h à 1 Hz) sans ralentir', () {
    // Course à 3 m/s avec virages, bruit GPS, altitude, et un arrêt de 30 s toutes les 20 min.
    final rng = math.Random(7);
    final raw = <TrackPoint>[];
    var x = 0.0, y = 0.0, heading = 0.0;
    for (var t = 0; t < 10800; t++) {
      final stopped = t % 1200 >= 1170;
      if (!stopped) {
        heading += (rng.nextDouble() - 0.5) * 0.1;
        x += 3 * math.cos(heading);
        y += 3 * math.sin(heading);
      }
      raw.add(
        TrackPoint(
          time: t0.add(Duration(seconds: t)),
          lat: lat0 + northDegrees(y + rng.nextDouble() - 0.5),
          lon: lon0 + eastDegrees(x + rng.nextDouble() - 0.5),
          ele: 50 + 10 * math.sin(t / 600) + rng.nextDouble() * 0.4,
          accuracy: 4 + rng.nextDouble() * 4,
        ),
      );
    }
    final live = LiveTracker(Sport.run);
    final sw = Stopwatch()..start();
    var slowest = 0;
    for (var i = 0; i < raw.length; i++) {
      final before = sw.elapsedMicroseconds;
      live.add(raw[i]);
      final snap = live.snapshot; // l'écran en demande un à chaque point
      expect(snap.pointCount, i + 1);
      slowest = math.max(slowest, sw.elapsedMicroseconds - before);
    }
    sw.stop();
    final kept = live.points.length;
    final stats = computeStats(activityOf(live.points));
    final snap = live.snapshot;
    stdout.writeln(
      'LiveTracker : $kept points en ${sw.elapsedMilliseconds} ms '
      '(point le plus lent $slowest µs) ; distance ${snap.distance.toStringAsFixed(1)} m '
      'contre ${stats.distance.toStringAsFixed(1)} m en différé',
    );
    expect(kept, 10800);
    expect(sw.elapsedMilliseconds, lessThan(1000));
    expect((snap.distance - stats.distance).abs() / stats.distance, lessThan(0.005));
    expect(snap.moving, closeTo(stats.moving, 1e-6));
  });
}
