import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/import_report.dart';
import 'package:sillage/data/importer.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_files.dart';

// Import avec le vrai domaine (lecteurs, statistiques, segments) : aucune doublure.

String _name(Activity a) => 'Sortie ${a.sport.name}';

void main() {
  late SillageStore store;
  late ActivityRepository activities;
  late ActivityImporter importer;
  late Directory work;

  setUp(() async {
    store = await openTestStore();
    activities = ActivityRepository(store, SettingsRepository(SqlKeyValueStore(store)));
    importer = ActivityImporter(activities);
    work = await Directory.systemTemp.createTemp('sillage_domaine_');
  });
  tearDown(() async {
    await closeTestStore(store);
    await work.delete(recursive: true);
  });

  test('GPX de l’émulateur : 1 km à 2 % près, relu depuis la base', () async {
    final report = await importer.importFiles([
      File('$fixtures/emulateur_1km.gpx'),
    ], defaultName: _name);
    expect(report.imported, hasLength(1));
    final summary = (await activities.list()).single;
    expect(summary.sport, Sport.run);
    expect(summary.distance, closeTo(1000, 20));
    expect((await activities.load(summary.id))!.points, hasLength(331));
  });

  test('archive Strava : noms et sports du CSV, doublon et ligne sans fichier écartés', () async {
    final report = await importer.importStravaArchive(
      Directory('$fixtures/archive_strava'),
      defaultName: _name,
    );
    // 12000000005 part à la même minute que 12000000003, même sport : doublon.
    expect(report.imported, hasLength(3));
    expect(report.skipped, ['activities/12000000005.gpx']);
    // La ligne sans fichier n'est pas importée, mais citée (essai S4, m7).
    expect(report.issues.map((i) => (i.file, i.kind)), [
      ('Marche (saisie à la main)', ImportIssueKind.noFile),
    ]);
    final byName = {for (final s in await activities.list()) s.name: s};
    expect(byName.keys, {'Footing émulateur', 'Boucle du bois', 'Sortie "longue", aller-retour'});
    expect(byName['Footing émulateur']!.distance, closeTo(1000, 20));
    expect(byName['Sortie "longue", aller-retour']!.sport, Sport.ride);
  });

  test('archive Strava : le sport du CSV sert au nettoyage d’un GPX sans type', () async {
    final root = Directory('${work.path}/archive')..createSync();
    Directory('${root.path}/activities').createSync();
    final csv = File('$fixtures/archive_strava/activities.csv').readAsLinesSync();
    File('${root.path}/activities.csv').writeAsStringSync(
      [csv.first, csv.firstWhere((l) => l.startsWith('12000000005,'))].join('\n'),
    );
    File(
      '$fixtures/archive_strava/activities/12000000005.gpx',
    ).copySync('${root.path}/activities/12000000005.gpx');

    final report = await importer.importStravaArchive(root, defaultName: _name);
    expect(report.imported, hasLength(1));
    final summary = (await activities.list()).single;
    expect(summary.sport, Sport.ride);
    expect(summary.name, 'Début de sortie vélo');
    // Lu comme une marche (plafond 5 m/s), le tracé serait vidé.
    expect((await activities.load(summary.id))!.points, hasLength(300));
  });
}
