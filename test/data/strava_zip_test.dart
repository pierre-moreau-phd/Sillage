import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/import_report.dart';
import 'package:sillage/data/importer.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/data/strava_zip.dart';
import 'package:sillage/data/zip_entry.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_files.dart';

// Critère 3 de bout en bout : un zip construit depuis test/fixtures/archive_strava/ (rangé dans
// un dossier, avec des fichiers sans intérêt et un nom piégé) est extrait puis importé avec le
// vrai domaine.

String _name(Activity a) => 'Sortie ${a.sport.name}';

/// Zip de l'échantillon, rangé sous [prefix], plus des entrées à ignorer.
File _sampleZip(Directory dir, {String prefix = 'export_42/'}) {
  final archive = Archive();
  final root = Directory('$fixtures/archive_strava');
  for (final f in root.listSync(recursive: true).whereType<File>()) {
    final relative = f.path.substring(root.path.length + 1);
    archive.addFile(ArchiveFile.bytes('$prefix$relative', f.readAsBytesSync()));
  }
  archive
    ..addFile(ArchiveFile.string('${prefix}profile.csv', 'Athlete Id\n1\n'))
    ..addFile(ArchiveFile.string('${prefix}media/photo.jpg', 'pas une photo'))
    ..addFile(ArchiveFile.string('${prefix}activities/../../evade.gpx', 'non'))
    ..addFile(ArchiveFile.string('${prefix}activities/.cache', 'non'));
  return File('${dir.path}/export.zip')..writeAsBytesSync(ZipEncoder().encodeBytes(archive));
}

void main() {
  late SillageStore store;
  late ActivityRepository activities;
  late Directory work;

  setUp(() async {
    store = await openTestStore();
    activities = ActivityRepository(store, SettingsRepository(SqlKeyValueStore(store)));
    work = await Directory.systemTemp.createTemp('sillage_zip_');
  });
  tearDown(() async {
    await closeTestStore(store);
    await work.delete(recursive: true);
  });

  test('archive zip : extraite puis importée entière, noms et sports du CSV', () async {
    final zip = _sampleZip(work);
    final out = Directory('${work.path}/out/x');

    final root = await extractStravaZip(zip, out);
    final extracted = root
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path.substring(root.path.length + 1))
        .toSet();
    expect(extracted, {
      'activities.csv',
      'activities/12000000001.gpx',
      'activities/12000000002.tcx.gz',
      'activities/12000000003.fit.gz',
      'activities/12000000005.gpx',
    });
    expect(File('${work.path}/out/evade.gpx').existsSync(), isFalse);

    final report = await ActivityImporter(activities).importStravaArchive(root, defaultName: _name);
    // Ligne 12000000004 sans fichier (saisie à la main) : pas de tracé, pas d'activité.
    // 12000000005 part à la même minute que 12000000003, même sport : doublon.
    expect(report.imported, [
      'activities/12000000001.gpx',
      'activities/12000000002.tcx.gz',
      'activities/12000000003.fit.gz',
    ]);
    expect(report.skipped, ['activities/12000000005.gpx']);
    // Essai S4, m7 : la ligne saisie à la main est citée dans le rapport.
    expect(report.issues.map((i) => (i.file, i.kind)), [
      ('Marche (saisie à la main)', ImportIssueKind.noFile),
    ]);

    final byName = {for (final s in await activities.list()) s.name: s};
    expect(byName.keys, {'Footing émulateur', 'Boucle du bois', 'Sortie "longue", aller-retour'});
    expect(byName['Footing émulateur']!.sport, Sport.run);
    expect(byName['Boucle du bois']!.sport, Sport.run);
    expect(byName['Sortie "longue", aller-retour']!.sport, Sport.ride);
    expect(byName['Footing émulateur']!.distance, closeTo(1000, 20));
    expect(byName['Boucle du bois']!.distance, closeTo(5000, 100));
    expect(byName['Sortie "longue", aller-retour']!.distance, closeTo(19994, 400));
  });

  test('archive à la racine du zip', () async {
    final root = await extractStravaZip(_sampleZip(work, prefix: ''), Directory('${work.path}/o'));
    expect(File('${root.path}/activities.csv').existsSync(), isTrue);
  });

  test('fichier qui n’est pas un zip, zip sans activities.csv : refusés', () async {
    final notZip = File('${work.path}/faux.zip')..writeAsStringSync('bonjour');
    await expectLater(
      extractStravaZip(notZip, Directory('${work.path}/a')),
      throwsA(isA<StravaZipException>().having((e) => e.error, 'error', StravaZipError.notZip)),
    );
    final noCsv = File('${work.path}/vide.zip')
      ..writeAsBytesSync(
        ZipEncoder().encodeBytes(Archive()..addFile(ArchiveFile.string('a.txt', 'a'))),
      );
    await expectLater(
      extractStravaZip(noCsv, Directory('${work.path}/b')),
      throwsA(isA<StravaZipException>().having((e) => e.error, 'error', StravaZipError.noCsv)),
    );
  });

  test(
    'entrée de plus de 64 Mo : pas décompressée, signalée « trop gros » (relecture S4 2.3)',
    () async {
      final csv = File('$fixtures/archive_strava/activities.csv').readAsStringSync();
      final archive = Archive()
        ..addFile(ArchiveFile.string('activities.csv', csv))
        ..addFile(ArchiveFile.bytes('activities/12000000001.gpx', Uint8List(maxImportBytes + 1)));
      final zip = File('${work.path}/gros.zip')
        ..writeAsBytesSync(ZipEncoder().encodeBytes(archive));
      expect(zip.lengthSync(), lessThan(1024 * 1024)); // quelques centaines de Ko compressés
      final root = await extractStravaZip(zip, Directory('${work.path}/g'));
      final report = await ActivityImporter(
        activities,
      ).importStravaArchive(root, defaultName: _name);
      final big = report.issues.where((i) => i.file == 'activities/12000000001.gpx').single;
      expect(big.kind, ImportIssueKind.tooLarge);
    },
  );

  test('writeZipEntry : flux vers le disque, refus au-delà du plafond annoncé', () {
    final bytes = Uint8List.fromList(List.generate(5000, (i) => i % 251));
    final zip = File('${work.path}/e.zip')
      ..writeAsBytesSync(
        ZipEncoder().encodeBytes(Archive()..addFile(ArchiveFile.bytes('e', bytes))),
      );
    final input = InputFileStream(zip.path);
    addTearDown(input.closeSync);
    final entry = ZipDecoder().decodeStream(input).single;
    expect(writeZipEntry(entry, '${work.path}/refus', 4999), isFalse);
    expect(File('${work.path}/refus').existsSync(), isFalse);
    expect(writeZipEntry(entry, '${work.path}/ok', 5000), isTrue);
    expect(File('${work.path}/ok').readAsBytesSync(), bytes);
  });
}
