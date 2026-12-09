// Tenue en charge de l'onglet Activités (critère 6) : 1 000 activités, mesurées sur l'ordinateur
// (SQLite par FFI ; construction, mise en page et peinture des images, sans le rendu GPU).
// Tag `perf` : `flutter test --exclude-tags perf` les écarte.
@Tags(['perf'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/activities/activities_screen.dart';
import 'package:sillage/ui/activities/activity_detail_data.dart';
import 'package:sillage/ui/activities/activity_tile.dart';
import 'package:sillage/ui/services.dart';

import 'activities_support.dart';

const count = 1000;

void main() {
  late Directory dir;
  late AppServices services;
  late String oldest;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('sillage_perf_ui_');
    services = await openActivityServices(dir);
    // 1 000 copies de la boucle de 5 km (1 538 points), une par jour en remontant le temps :
    // vrais tracés, vraies statistiques (`computeStats`), seules les dates diffèrent.
    final loop = fixtureActivity('course_boucle_5km.gpx', 'Boucle');
    final sw = Stopwatch()..start();
    for (var k = 0; k < count; k++) {
      final shift = Duration(days: k);
      final copy = Activity(
        id: newId(),
        sport: loop.sport,
        name: 'Boucle n° ${count - k}',
        start: loop.start.subtract(shift),
        points: [
          for (final p in loop.points)
            TrackPoint(time: p.time.subtract(shift), lat: p.lat, lon: p.lon, ele: p.ele),
        ],
        source: loop.source,
      );
      final prepared = prepareActivity(copy, autoPause: true, segments: const []);
      await services.activities.commit(prepared, notify: false);
      if (k == count - 1) oldest = copy.id;
    }
    stdout.writeln('Préparation : $count activités en ${sw.elapsedMilliseconds} ms');
  });
  tearDownAll(() async {
    await services.store.close();
    await dir.delete(recursive: true);
  });

  test('lecture des 1 000 résumés', () async {
    final runs = <int>[];
    for (var i = 0; i < 5; i++) {
      final sw = Stopwatch()..start();
      final list = await services.activities.list();
      runs.add(sw.elapsedMicroseconds);
      expect(list, hasLength(count));
    }
    runs.sort();
    stdout.writeln('list() : médiane ${runs[2] / 1000} ms (5 lectures)');
    expect(runs[2], lessThan(500000));
  });

  test('détail de la sortie la plus récente : records comparés aux 999 autres', () async {
    final newest = (await services.activities.list()).first.id;
    final sw = Stopwatch()..start();
    final detail = await loadActivityDetail(services, newest);
    stdout.writeln(
      'Détail (tracé, statistiques, records sur 999 sorties) : ${sw.elapsedMilliseconds} ms',
    );
    expect(detail, isNotNull);
    expect(detail!.records, isEmpty); // même tracé que les précédentes : aucun record strict
    expect((await loadActivityDetail(services, oldest))!.records, isNotEmpty);
  });

  testWidgets('liste fluide : construction paresseuse, images courtes au défilement', (
    tester,
  ) async {
    // Écran de téléphone : 1080 × 2400 px, densité 2,625 (411 × 914 dp).
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final first = Stopwatch()..start();
    await tester.pumpWidget(activityApp(services, const ActivitiesScreen(mapTiles: false)));
    await tester.pump(); // lecture des résumés
    await tester.pump(); // première image de la liste
    first.stop();
    final built = find.byType(ActivityTile).evaluate().length;
    stdout.writeln('Première image : ${first.elapsedMilliseconds} ms, $built lignes construites');
    expect(built, lessThan(30));

    // Défilement de toute la liste par pas de 600 dp ; durée de chaque image.
    final frames = <int>[];
    while (find.text('Boucle n° 1').evaluate().isEmpty) {
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      final sw = Stopwatch()..start();
      await tester.pump();
      frames.add(sw.elapsedMicroseconds);
      expect(find.byType(ActivityTile).evaluate().length, lessThan(40));
      if (frames.length > 2000) fail('fin de liste jamais atteinte');
    }
    frames.sort();
    final mean = frames.reduce((a, b) => a + b) / frames.length;
    stdout.writeln(
      'Défilement : ${frames.length} images, moyenne ${(mean / 1000).toStringAsFixed(2)} ms, '
      'médiane ${frames[frames.length ~/ 2] / 1000} ms, max ${frames.last / 1000} ms',
    );
    expect(frames[frames.length ~/ 2], lessThan(16000));
  });
}
