import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/import_report.dart';
import 'package:sillage/data/importer.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_domain.dart';
import '../support/fake_files.dart';

String _name(Activity a) => 'Sortie ${a.sport.name}';

void main() {
  late SillageStore store;
  late ActivityRepository activities;
  late ActivityImporter importer;
  late Directory work;

  setUp(() async {
    store = await openTestStore();
    final settings = SettingsRepository(SqlKeyValueStore(store));
    activities = ActivityRepository(store, settings, stats: fakeStats, efforts: fakeEfforts);
    importer = ActivityImporter(
      activities,
      parse: fakeParse,
      parseCsv: fakeCsv,
      stats: fakeStats,
      efforts: fakeEfforts,
    );
    work = await Directory.systemTemp.createTemp('sillage_import_');
  });
  tearDown(() async {
    await closeTestStore(store);
    await work.delete(recursive: true);
  });

  test('fichiers isolés : importées, doublons ignorés, erreurs avec leur raison', () async {
    final noName = File('${work.path}/sans_nom.gpx')
      ..writeAsStringSync(
        File(
          '$fixtures/course_portion_a.gpx',
        ).readAsStringSync().replaceFirst(RegExp(r'<name>[^<]*</name>'), '<name></name>'),
      );
    final files = [
      File('$fixtures/course_boucle_5km.gpx'),
      File('$fixtures/velo_aller_retour_20km.gpx'),
      File('$fixtures/course_boucle_5km.gpx'), // doublon dans le même lot
      noName,
      File('${work.path}/vide.gpx')..writeAsStringSync('<gpx></gpx>'),
      File('${work.path}/notes.txt')..writeAsStringSync('rien'),
      File('${work.path}/absent.gpx'),
    ];
    final progress = <int>[];
    final report = await importer.importFiles(
      files,
      defaultName: _name,
      onProgress: (done, total) {
        expect(total, files.length);
        progress.add(done);
      },
    );
    expect(report.imported, [
      'course_boucle_5km.gpx',
      'velo_aller_retour_20km.gpx',
      'sans_nom.gpx',
    ]);
    expect(report.skipped, ['course_boucle_5km.gpx']);
    expect(
      [for (final i in report.issues) (i.file, i.kind)],
      [
        ('vide.gpx', ImportIssueKind.invalid),
        ('notes.txt', ImportIssueKind.invalid),
        ('absent.gpx', ImportIssueKind.unreadable),
      ],
    );
    expect(report.issues.first.detail, 'Aucun point GPS dans le fichier.');
    expect(report.total, files.length);
    expect(progress, [1, 2, 3, 4, 5, 6, 7]);

    final list = await activities.list();
    expect({for (final s in list) s.name}, {'Boucle du bois', 'Aller-retour à vélo', 'Sortie run'});
    final ride = list.firstWhere((s) => s.sport == Sport.ride);
    expect(ride.start, DateTime.utc(2026, 11, 4, 13));
  });

  test('fichier de plus de 64 Mo : refusé sans être lu (relecture S4 2.1)', () async {
    // Fichier creux : 64 Mo + 1 octet annoncés, presque rien sur le disque.
    final big = File('${work.path}/enorme.gpx');
    final raf = big.openSync(mode: FileMode.write)
      ..setPositionSync(maxImportBytes)
      ..writeByteSync(0);
    raf.closeSync();
    final report = await importer.importFiles([big], defaultName: _name);
    expect(report.issues.single.kind, ImportIssueKind.tooLarge);
    expect(await activities.count(), 0);
  });

  test('archive Strava : nom et sport du CSV, fichier manquant, doublon', () async {
    await Directory('${work.path}/activities').create();
    File('$fixtures/course_portion_b.gpx').copySync('${work.path}/activities/111.gpx');
    File('$fixtures/course_portion_c.gpx').copySync('${work.path}/activities/222.gpx');
    File('${work.path}/activities.csv').writeAsStringSync(
      'Activity Date,Activity Name,Activity Type,Filename\n'
      '2026-11-14T08:00:00Z,Footing du samedi,Ride,activities/111.gpx\n'
      '2026-11-21T08:00:20Z,Fractionné,Run,activities/222.gpx\n'
      '2026-11-22T08:00:00Z,Perdue,Run,activities/333.gpx\n'
      '2026-11-23T08:00:00Z,Saisie à la main,Run,\n',
    );
    // Déjà présente : la course C, enregistrée à 20 s près.
    await activities.save(
      fakeParse('c.gpx', File('$fixtures/course_portion_c.gpx').readAsBytesSync()),
    );

    final report = await importer.importStravaArchive(work, defaultName: _name);
    expect(report.imported, ['activities/111.gpx']);
    expect(report.skipped, ['activities/222.gpx']);
    // Essai S4, m7 : la ligne saisie à la main est citée, pas passée sous silence.
    expect(report.issues.map((i) => (i.file, i.kind)), [
      ('Saisie à la main', ImportIssueKind.noFile),
      ('activities/333.gpx', ImportIssueKind.missingFile),
    ]);
    final imported = (await activities.list()).firstWhere((s) => s.name == 'Footing du samedi');
    // Le sport du CSV l'emporte sur celui du fichier (« running »), dès la lecture.
    expect(imported.sport, Sport.ride);
  });

  test('archive sans activities.csv : une erreur claire', () async {
    final report = await importer.importStravaArchive(work, defaultName: _name);
    expect(report.imported, isEmpty);
    expect(report.issues.single.kind, ImportIssueKind.noCsv);
  });
}
