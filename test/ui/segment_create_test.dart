// Création d'un segment depuis le détail, sur les trois courses de `tool/parcours.dart` qui
// suivent la même portion de 800 m (critère 5 : passages retrouvés, temps juste à 1 s près).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/activities/activities_screen.dart';
import 'package:sillage/ui/activities/track_distances.dart';
import 'package:sillage/ui/format.dart';
import 'package:sillage/ui/services.dart';

import 'activities_support.dart';

/// Temps théoriques sur la portion (`test/fixtures/README.md`) ; A y entre 269,82 s après son
/// départ et en sort à 485,82 s.
const expectedSeconds = {'Course A': 216.0, 'Course B': 252.0, 'Course C': 288.0};
const entryA = 269.82, exitA = 485.82;

/// Indice du point de [a] le plus proche de l'instant [seconds] après le départ : là où un
/// coureur poserait le curseur sur l'extrémité de la portion.
int at(Activity a, double seconds) {
  var best = 0, bestGap = double.infinity;
  for (var i = 0; i < a.points.length; i++) {
    final gap = (a.points[i].time.difference(a.start).inMilliseconds / 1000 - seconds).abs();
    if (gap < bestGap) (best, bestGap) = (i, gap);
  }
  return best;
}

void main() {
  late Directory dir;
  late AppServices services;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_segment_ui_');
    services = await openActivityServices(dir);
  });
  tearDown(() async {
    await services.store.close();
    await dir.delete(recursive: true);
  });

  testWidgets('segment créé sur A : retrouvé dans A, B et C, temps à 1 s près', (tester) async {
    final ids = <String, String>{};
    for (final (file, name) in [
      ('course_portion_a.gpx', 'Course A'),
      ('course_portion_b.gpx', 'Course B'),
      ('course_portion_c.gpx', 'Course C'),
    ]) {
      ids[name] = (await services.activities.save(fixtureActivity(file, name))).id;
    }
    final a = (await services.activities.load(ids['Course A']!))!;
    final track = TrackDistances(a.points);
    final from = track.cumulative[at(a, entryA)];
    final to = track.cumulative[at(a, exitA)];

    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? opened;
    await tester.pumpWidget(
      activityApp(services, ActivitiesScreen(mapTiles: false, onOpenSegment: (id) => opened = id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Course A'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Créer un segment'));
    await tester.pumpAndSettle();

    // Bouton inactif sans nom.
    expect(find.text('Nouveau segment'), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Créer le segment');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);

    // Les deux curseurs sur la portion (distances depuis le départ de A).
    tester.widget<RangeSlider>(find.byType(RangeSlider)).onChanged!(RangeValues(from, to));
    await tester.pump();
    expect(find.text('${formatKm(from)} km'), findsOneWidget);
    expect(find.text('${formatKm(to)} km'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Allée de la portion');
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Segment « Allée de la portion » créé : 3 passages.'), findsOneWidget);
    final segment = (await services.segments.list()).single;
    expect(segment.length, closeTo(800, 25));
    final efforts = await services.segments.efforts(segment.id);
    expect(efforts, hasLength(3));
    for (final MapEntry(key: name, value: expected) in expectedSeconds.entries) {
      final e = efforts.singleWhere((e) => e.activityId == ids[name]);
      stdout.writeln('$name : ${e.seconds.toStringAsFixed(2)} s (théorie $expected s)');
      expect(e.seconds, closeTo(expected, 1), reason: name);
    }

    // Dans le détail de A : le passage, son temps et son rang (A est la plus rapide).
    expect(find.text('Segments'), findsOneWidget);
    expect(find.text('Allée de la portion'), findsOneWidget);
    expect(find.text('1er sur 3'), findsWidgets); // aussi dans « Meilleurs temps »
    final mine = efforts.singleWhere((e) => e.activityId == ids['Course A']);
    expect(find.text(formatSeconds(mine.seconds)), findsWidgets);
    await tester.tap(find.text('Allée de la portion'));
    expect(opened, segment.id);
  });
}
