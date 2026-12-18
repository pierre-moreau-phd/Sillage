import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/activities/activity_detail_screen.dart';
import 'package:sillage/ui/activities/detail_sections.dart';
import 'package:sillage/ui/activities/speed_track.dart';
import 'package:sillage/ui/l10n/app_text.dart';
import 'package:sillage/ui/services.dart';
import 'package:sillage/ui/tokens.dart';

import '../domain/helpers.dart';
import 'activities_support.dart';

void main() {
  late Directory dir;
  late AppServices services;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_insights_');
    services = await openActivityServices(dir);
  });
  tearDown(() async {
    await services.store.close();
    await dir.delete(recursive: true);
  });

  Future<void> show(WidgetTester tester, String id) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      activityApp(services, ActivityDetailScreen(activityId: id, mapTiles: false)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String section) async {
    await tester.tap(find.text(section));
    await tester.pumpAndSettle();
  }

  /// 25 min de course, seconde moitié plus rapide, comme une montre l'enregistre.
  Activity watchRun({String id = '0123456789abcdef', DateTime? start}) => Activity(
    id: id,
    sport: Sport.run,
    name: 'Amiens',
    start: start ?? t0,
    source: ActivitySource.garmin,
    watch: const WatchData(
      distance: 5012.62,
      calories: 394,
      trainingLoad: 41.5,
      aerobicEffect: 2.5,
      vo2max: 49,
      strideMeters: 0.7975,
      hrZoneBounds: [103, 122, 144, 165, 185, 206],
      hrZoneSeconds: [135, 1204, 676, 140, 0],
      ascent: 32.4,
      descent: 42.1,
    ),
    points: [
      for (final p in eastTrack(1500, (t) => t <= 750 ? 2.5 : 3.5, ele: (_) => 50, start: start))
        TrackPoint(
          time: p.time,
          lat: p.lat,
          lon: p.lon,
          ele: p.ele,
          hr: 142,
          cadence: 172,
          power: 280,
        ),
    ],
  );

  testWidgets('sortie de la montre : chiffres secondaires, légende et tous les blocs', (
    tester,
  ) async {
    final a = watchRun();
    await services.activities.save(a);
    await services.activities.save(
      watchRun(id: 'fedcba9876543210', start: t0.subtract(const Duration(days: 7))),
    );
    await show(tester, a.id);
    Finder figure(String s) => find.text(s, findRichText: true);
    expect(figure('172 pas/min'), findsOneWidget);
    expect(figure('280 W'), findsOneWidget);
    expect(figure('394 kcal'), findsOneWidget);
    // Légende : 2,5 m/s = 6:40 /km ; 3,5 m/s = 4:46 /km.
    expect(find.text('6:40'), findsOneWidget);
    expect(find.text('4:46 /km'), findsOneWidget);

    await open(tester, 'Zones cardio');
    expect(find.text('Zone 2 · 122–144'), findsOneWidget);
    expect(find.text('56 %'), findsOneWidget); // 1204 s sur 2155 s
    await open(tester, "Répartition de l'allure");
    expect(find.text('Temps en mouvement, en min/km.'), findsOneWidget);
    await open(tester, 'Meilleurs temps');
    expect(find.text('1er sur 2'), findsWidgets);
    await open(tester, 'Sorties de distance proche');
    expect(find.textContaining('1re sur 2 · moyenne des autres'), findsOneWidget);
    await open(tester, "D'après la montre");
    expect(find.text('5,01 km'), findsOneWidget);
    expect(find.text('0,80 m'), findsOneWidget);
    expect(find.text('2,5 sur 5'), findsOneWidget);
    await open(tester, 'Autres chiffres');
    expect(find.text('Allure équivalente à plat'), findsOneWidget);
    expect(find.text('Dérive cardiaque'), findsOneWidget);
    await open(tester, 'Courbes');
    expect(find.textContaining('Puissance · moyenne'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dénivelé : dit s’il vient de Garmin ou du GPS', (tester) async {
    final a = watchRun();
    Future<void> show(WatchData? watch) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppText.localizationsDelegates,
        supportedLocales: AppText.supportedLocales,
        theme: sillageTheme(Brightness.light),
        home: Scaffold(
          body: KeyFigures(stats: computeStats(a), sport: a.sport, watch: watch),
        ),
      ),
    );
    await show(a.watch);
    expect(find.text('D+ (Garmin)'), findsOneWidget);
    expect(find.textContaining('32', findRichText: true), findsWidgets);
    await show(null);
    expect(find.text('D+ (GPS)'), findsOneWidget);
  });

  testWidgets('tracé sans cardio ni montre : aucun bloc vide', (tester) async {
    final saved = await services.activities.save(
      fixtureActivity('course_boucle_5km.gpx', 'Boucle du bois'),
    );
    await show(tester, saved.id);
    expect(find.text('Cardio moyen'), findsNothing);
    expect(find.text('Zones cardio'), findsNothing);
    expect(find.text("D'après la montre"), findsNothing);
    expect(find.text('Sorties de distance proche'), findsNothing);
    expect(find.textContaining('de la plus lente à la plus rapide'), findsOneWidget);
  });

  group('tracé coloré', () {
    final line = [for (var i = 0; i < 6; i++) LatLng(48.0 + i, 2)];

    test('segments voisins de même teinte regroupés, sans trou, sur un liseré', () {
      final lines = speedLines(line, const [0, 0, 0, 1, 1, null], stopped: Colors.grey);
      expect(lines.first.points, line);
      expect(lines.first.color, SillageColors.trackCasing);
      expect(
        [for (final l in lines.skip(1)) l.color],
        [SillageColors.speedRamp.first, SillageColors.speedRamp.last, Colors.grey],
      );
      expect([for (final l in lines.skip(1)) l.points.length], [3, 3, 2]);
      for (var i = 2; i < lines.length; i++) {
        expect(lines[i].points.first, lines[i - 1].points.last);
      }
    });

    test('couleurs : bornes et milieu de l’échelle', () {
      expect(speedColor(0), SillageColors.speedRamp.first);
      expect(speedColor(0.5), SillageColors.speedRamp[2]);
      expect(speedColor(1), SillageColors.speedRamp.last);
      expect(speedColor(7), SillageColors.speedRamp.last);
      expect(speedColorIn((2, 4), 3), SillageColors.speedRamp[2]);
    });

    test('tracé de deux points : une ligne', () {
      final lines = speedLines(line.take(2).toList(), const [null, 1], stopped: Colors.grey);
      expect(lines, hasLength(2));
      expect(lines, everyElement(isA<Polyline>()));
    });
  });
}
