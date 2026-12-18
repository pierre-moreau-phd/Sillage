import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/activities/activities_screen.dart';
import 'package:sillage/ui/activities/activity_actions.dart';
import 'package:sillage/ui/activities/activity_tile.dart';
import 'package:sillage/ui/activities/latest_card.dart';
import 'package:sillage/ui/activities/track_map.dart';
import 'package:sillage/ui/format.dart';
import 'package:sillage/ui/services.dart';
import 'package:sillage/ui/widgets/shape_paint.dart';

import '../support/fake_files.dart';
import 'activities_support.dart';

void main() {
  late Directory dir;
  late AppServices services;
  late List<Activity> shared;
  late List<Activity> savedGpx;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_activities_');
    services = await openActivityServices(dir);
    shared = [];
    savedGpx = [];
  });
  tearDown(() async {
    await services.store.close();
    await dir.delete(recursive: true);
  });

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      activityApp(
        services,
        ActivitiesScreen(
          mapTiles: false,
          shareGpx: (a, {save = false}) async {
            (save ? savedGpx : shared).add(a);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDetail(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  Future<void> menu(WidgetTester tester, String action) async {
    await tester.tap(find.byTooltip('Actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action).last);
    await tester.pumpAndSettle();
  }

  testWidgets('liste vide : message, pas de totaux', (tester) async {
    await show(tester);
    expect(find.text('Aucune activité'), findsOneWidget);
    expect(find.byType(WeekHeader), findsNothing);
  });

  testWidgets('semaine sans sortie : le titre seul, pas de zéros', (tester) async {
    await services.activities.save(
      sampleActivity(
        name: 'Sortie ancienne',
        start: DateTime.now().toUtc().subtract(const Duration(days: 30)),
      ),
    );
    await show(tester);
    expect(find.text('Cette semaine · Aucune sortie'), findsOneWidget);
    expect(find.text('Distance'), findsNothing);
    expect(find.text('Sortie ancienne'), findsOneWidget);
  });

  testWidgets('liste : totaux de la semaine, puis du plus récent au plus ancien, '
      'mise à jour à chaque changement', (tester) async {
    await services.activities.save(fixtureActivity('course_boucle_5km.gpx', 'Boucle du bois'));
    final recent = sampleActivity(
      name: 'Footing de la semaine',
      start: DateTime.now().toUtc().subtract(const Duration(minutes: 3)),
    );
    await services.activities.save(recent);
    await show(tester);

    // Totaux : ceux du domaine (`weeklyTotals`) pour la semaine en cours.
    final week = weeklyTotals(await services.activities.list(), weeks: 1, now: DateTime.now());
    expect(find.textContaining('Cette semaine · ${week.single.count} sortie'), findsOneWidget);
    expect(find.text('${formatKm(week.single.distance)} km'), findsWidgets);

    final first = tester.getTopLeft(find.text('Footing de la semaine'));
    final second = tester.getTopLeft(find.text('Boucle du bois'));
    expect(first.dy, lessThan(second.dy));
    final boucle = (await services.activities.list()).last;
    expect(find.textContaining('${formatKm(boucle.distance)} km'), findsOneWidget);

    await services.activities.rename(boucle.id, 'Tour du lac');
    await tester.pumpAndSettle();
    expect(find.text('Tour du lac'), findsOneWidget);
  });

  testWidgets('liste : la dernière sortie avec sa carte, les autres par mois avec leur forme', (
    tester,
  ) async {
    await services.activities.save(fixtureActivity('course_boucle_5km.gpx', 'Boucle du bois'));
    await services.activities.save(fixtureActivity('emulateur_1km.gpx', 'Essai du matin'));
    await show(tester);
    final all = await services.activities.list();
    expect(
      find.descendant(of: find.byType(LatestCard), matching: find.text(all.first.name)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(LatestCard), matching: find.byType(TrackMap)),
      findsOneWidget,
    );
    expect(find.byType(MonthHeader), findsOneWidget);
    expect(find.byType(ActivityTile), findsOneWidget);
    expect(find.byType(ShapeThumb), findsOneWidget);
    await tester.tap(find.byType(LatestCard));
    await tester.pumpAndSettle();
    expect(find.text('Courbes'), findsOneWidget);
  });

  testWidgets('détail : chiffres clés, records battus, kilomètres en liste', (tester) async {
    final saved = await services.activities.save(
      fixtureActivity('course_boucle_5km.gpx', 'Boucle du bois'),
    );
    await show(tester);
    await openDetail(tester, 'Boucle du bois');

    final stats = (await services.activities.stats(saved.id))!;
    expect(find.text('Boucle du bois'), findsOneWidget); // sous la carte, pas encore dans la barre
    // Chiffres clés (texte enrichi : valeur puis unité).
    Finder figure(String s) => find.text(s, findRichText: true);
    expect(figure('${formatKm(stats.distance)} km'), findsOneWidget);
    expect(figure(formatSeconds(stats.moving)), findsOneWidget);
    expect(figure('${formatPace(1000 / stats.avgSpeed)} /km'), findsOneWidget);
    expect(figure('${formatMeters(stats.elevationGain)} m'), findsWidgets);
    // Première sortie : chaque distance atteinte est un record, sans ancien temps.
    expect(find.text('${stats.bestEfforts.length} records battus'), findsOneWidget);
    expect(find.text('5 km'), findsWidgets);
    expect(find.text(formatSeconds(stats.bestEfforts[5000]!)), findsWidgets);
    expect(find.text('premier temps'), findsNWidgets(stats.bestEfforts.length));

    // Kilomètres : visibles sans rien déplier.
    await tester.scrollUntilVisible(
      find.text('D± (GPS)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(ExpansionTile), findsNothing);
    final split = stats.splits.first;
    expect(find.text(formatPace(split.seconds / split.meters * 1000)), findsWidgets);
  });

  testWidgets('records battus : comparés aux sorties du même sport parties avant', (tester) async {
    // Boucle (02-11, environ 5:00/km), A (07-11, 4:30/km), B (14-11, 5:15/km).
    final boucle = await services.activities.save(
      fixtureActivity('course_boucle_5km.gpx', 'Boucle du bois'),
    );
    await services.activities.save(fixtureActivity('course_portion_a.gpx', 'A rapide'));
    await services.activities.save(fixtureActivity('course_portion_b.gpx', 'B lente'));
    final before = (await services.activities.stats(boucle.id))!.bestEfforts;
    await show(tester);

    // B est plus lente que la boucle et que A : aucun record.
    await openDetail(tester, 'B lente');
    expect(find.textContaining('battu'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    // A bat la boucle sur 400 m, 1 km et 1 mile ; l'ancien temps est celui de la boucle.
    await openDetail(tester, 'A rapide');
    expect(find.text('3 records battus'), findsOneWidget);
    for (final (label, target) in [('400 m', 400), ('1 km', 1000), ('1 mile', 1609)]) {
      expect(find.text(label), findsWidgets);
      expect(find.text('avant ${formatSeconds(before[target]!)}'), findsOneWidget);
    }
    expect(find.text('premier temps'), findsNothing);
  });

  testWidgets('renommer puis supprimer (avec confirmation)', (tester) async {
    final saved = await services.activities.save(
      fixtureActivity('emulateur_1km.gpx', 'Essai du matin'),
    );
    await show(tester);
    await openDetail(tester, 'Essai du matin');

    await menu(tester, 'Renommer');
    await tester.enterText(find.byType(TextField), 'Tour du parc');
    await tester.tap(find.widgetWithText(TextButton, 'Renommer'));
    await tester.pumpAndSettle();
    expect(find.text('Tour du parc'), findsOneWidget);
    expect((await services.activities.load(saved.id))!.name, 'Tour du parc');

    await menu(tester, 'Supprimer');
    expect(find.text('Supprimer cette activité ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Annuler'));
    await tester.pumpAndSettle();
    expect(await services.activities.count(), 1);

    await menu(tester, 'Supprimer');
    await tester.tap(find.widgetWithText(TextButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(await services.activities.count(), 0);
    expect(find.text('« Tour du parc » supprimée.'), findsOneWidget);
    expect(find.text('Aucune activité'), findsOneWidget);
  });

  testWidgets('exporter en GPX : le fichier écrit relit les mêmes points', (tester) async {
    final saved = await services.activities.save(
      fixtureActivity('emulateur_1km.gpx', 'Essai du matin'),
    );
    await show(tester);
    await openDetail(tester, 'Essai du matin');
    await menu(tester, 'Partager en GPX');

    // Relecture S4 7.2 : la vraie écriture (celle du partage), dans un dossier temporaire, puis
    // le fichier relu comparé à la sortie rangée en base, point par point.
    expect(shared, hasLength(1));
    final file = writeGpxFile(shared.single, Directory('${dir.path}/export'));
    expect(file.path, endsWith(gpxFileName(shared.single)));
    final back = parseGpx(file.readAsStringSync());
    final stored = (await services.activities.load(saved.id))!;
    expect((back.name, back.sport, back.start), (stored.name, stored.sport, stored.start));
    expect(back.points, hasLength(stored.points.length));
    for (var i = 0; i < stored.points.length; i++) {
      final (p, q) = (back.points[i], stored.points[i]);
      expect(p.time, q.time);
      expect(p.lat, closeTo(q.lat, 1e-7));
      expect(p.lon, closeTo(q.lon, 1e-7));
      expect(p.ele, closeTo(q.ele!, 0.01));
    }

    // Essai S4, M3 : « Enregistrer en GPX… » écrit un fichier choisi, et le dit.
    await menu(tester, 'Enregistrer en GPX…');
    expect(savedGpx, hasLength(1));
    expect(find.text('Fichier GPX enregistré.'), findsOneWidget);
  });
}
