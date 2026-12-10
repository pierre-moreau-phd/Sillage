// Robustesse de l'interface (S5) : essais de la relecture S4 (`ui/ui_probe_test.dart`,
// `ui/ui_probe2_test.dart`) gardés comme tests de non-régression.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/garmin/key_vault.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/segment_repository.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/recorder_service.dart';
import 'package:sillage/ui/activities/activity_detail_screen.dart';
import 'package:sillage/ui/activities/segment_create_screen.dart';
import 'package:sillage/ui/screens/settings_screen.dart';
import 'package:sillage/ui/services.dart';
import 'package:sillage/ui/settings/garmin_screen.dart';
import 'package:sillage/ui/settings/import_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_domain.dart';
import '../support/fake_record.dart';
import '../support/fake_ui.dart';
import 'activities_support.dart';

/// Calcul des passages lent (2 s) : laisse le temps d'appuyer sur Retour.
Future<T> _slowWorker<T>(FutureOr<T> Function() task) async {
  await Future<void>.delayed(const Duration(seconds: 2));
  return task();
}

Future<AppServices> _slowSegmentServices(Directory dir) async {
  sqfliteFfiInit();
  final store = await SillageStore.open(dir, factory: databaseFactoryFfiNoIsolate);
  final settings = SettingsRepository(MemoryKeyValueStore());
  final location = FakeLocation();
  return AppServices(
    store: store,
    settings: settings,
    activities: ActivityRepository(store, settings, worker: runInline),
    segments: SegmentRepository(store, worker: _slowWorker),
    recorder: RecorderService(
      location: location,
      journalFile: File('${dir.path}/recording.journal'),
      autoPause: () async => true,
      tracker: fakeTracker,
    ),
    permissions: FakePermissions(),
    location: location,
  );
}

/// Coffre Garmin qui ne se déchiffre plus.
class _BrokenVault implements KeyVault {
  @override
  Future<String?> read() async => throw PlatformException(code: 'Exception', message: 'BadPadding');

  @override
  Future<void> write(String key) async {}

  @override
  Future<void> delete() async {}
}

void main() {
  late Directory dir;
  late AppServices services;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('robustesse_');
    services = await openActivityServices(dir);
  });
  tearDown(() async {
    await services.store.close();
    await dir.delete(recursive: true);
  });

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('Retour pendant « Créer le segment » : l\'écran du dessous reste (5.1)', (
    tester,
  ) async {
    final slowDir = Directory.systemTemp.createTempSync('robustesse_lent_');
    final slow = (await tester.runAsync(() => _slowSegmentServices(slowDir)))!;
    addTearDown(
      () => tester.runAsync(() async {
        await slow.store.close();
        await slowDir.delete(recursive: true);
      }),
    );
    final saved = await slow.activities.save(fixtureActivity('course_portion_a.gpx', 'Course A'));
    final a = (await slow.activities.load(saved.id))!;
    tall(tester);
    await tester.pumpWidget(activityApp(slow, const Scaffold(body: Text('ACCUEIL'))));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('DESSOUS')))),
    );
    await tester.pumpAndSettle();
    unawaited(
      nav.push(
        MaterialPageRoute<SegmentCreated>(
          builder: (_) => SegmentCreateScreen(activity: a, mapTiles: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Seg');
    await tester.pump();
    await tester.tap(find.text('Créer le segment'));
    await tester.pump();
    await tester.tap(find.byTooltip('Retour'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('DESSOUS'), findsOneWidget);
    expect(await slow.segments.list(), hasLength(1));
  });

  testWidgets('Retour pendant un import de sorties sans nom : l\'import va au bout (1.5)', (
    tester,
  ) async {
    final h = (await tester.runAsync(UiHarness.open))!;
    addTearDown(() => tester.runAsync(h.close));
    final changes = <void>[];
    final sub = h.services.activities.changes.listen(changes.add);
    addTearDown(sub.cancel);
    h.files.picks = [
      File('test/fixtures/course_portion_b.fit'),
      File('test/fixtures/velo_aller_retour_20km.fit'),
    ];
    await tester.pumpWidget(h.app(const Scaffold(body: Text('ACCUEIL'))));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => const ImportScreen())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fichiers GPX, TCX ou FIT'));
    await tester.pump();
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 100 && changes.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect((await tester.runAsync(h.services.activities.list))!, hasLength(2));
    expect(changes, isNotEmpty);
  });

  // Abîmé (5.4), ou absent : restauré d'une sauvegarde à laquelle il manquait (1.8).
  for (final missing in [false, true]) {
    final label = missing ? 'absent' : 'abîmé';
    testWidgets('Tracé $label : « Tracé illisible » et Supprimer, pas un écran vide', (
      tester,
    ) async {
      final saved = await services.activities.save(fixtureActivity('emulateur_1km.gpx', 'Essai'));
      final track = services.store.tracks.file(saved.id);
      missing ? track.deleteSync() : track.writeAsBytesSync([1, 2, 3]);
      final previous = FlutterError.onError;
      final errors = <FlutterErrorDetails>[];
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = previous);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(activityApp(services, const Scaffold(body: Text('LISTE'))));
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    ActivityDetailScreen(key: nav, activityId: saved.id, mapTiles: false),
              ),
            ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tracé illisible'), findsOneWidget);
      expect(errors, hasLength(1));
      await tester.tap(find.byTooltip('Supprimer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Supprimer').last);
      await tester.pumpAndSettle();
      expect(find.text('LISTE'), findsOneWidget);
      expect(await services.activities.count(), 0);
    });
  }

  testWidgets('Sortie d\'un seul point : détail et création de segment sans erreur (4.6)', (
    tester,
  ) async {
    final t0 = DateTime.utc(2026, 12, 1, 7);
    final one = Activity(
      id: newId(),
      sport: Sport.ride,
      name: 'Un point',
      start: t0,
      points: [TrackPoint(time: t0, lat: 49.89, lon: 2.30, ele: 30)],
      source: ActivitySource.record,
    );
    final saved = await services.activities.save(one);
    tall(tester);
    await tester.pumpWidget(
      activityApp(services, ActivityDetailScreen(activityId: saved.id, mapTiles: false)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courbes'));
    await tester.pumpAndSettle();
    // Pas de courbe vide sous un titre, pas de « pas d'altitude » quand le point en a une.
    expect(find.textContaining("Pas d'altitude"), findsNothing);
    expect(find.textContaining('moyenne sur'), findsNothing);
    expect(find.text('Trop peu de points pour tracer une courbe.'), findsOneWidget);
    final a = (await services.activities.load(saved.id))!;
    await tester.pumpWidget(
      activityApp(services, SegmentCreateScreen(activity: a, mapTiles: false)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final (label, screen) in [
    ('Réglages', const SettingsScreen()),
    ('Garmin', const GarminScreen()),
  ]) {
    testWidgets('Coffre Garmin illisible : écran $label affiché, clé à saisir (5.2)', (
      tester,
    ) async {
      final h = (await tester.runAsync(() => UiHarness.open(garminKey: _BrokenVault())))!;
      addTearDown(() => tester.runAsync(h.close));
      tall(tester);
      await tester.pumpWidget(h.app(screen));
      await settle(tester);
      expect(
        find.byType(ListTile).evaluate().length + find.byType(TextField).evaluate().length,
        greaterThan(0),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
