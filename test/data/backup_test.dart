import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/backup.dart';
import 'package:sillage/data/segment_repository.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_domain.dart';
import '../support/fake_files.dart';

void main() {
  late SillageStore store;
  late SettingsRepository settings;
  late ActivityRepository activities;
  late SegmentRepository segments;
  late BackupService backup;
  late Directory out;
  var restored = 0;

  setUp(() async {
    store = await openTestStore();
    settings = SettingsRepository(SqlKeyValueStore(store));
    activities = ActivityRepository(store, settings, stats: fakeStats, efforts: fakeEfforts);
    segments = SegmentRepository(store, fromActivity: fakeSegment, efforts: fakeEfforts);
    backup = BackupService(store, onRestored: () => restored++);
    out = await Directory.systemTemp.createTemp('sillage_backup_');
  });
  tearDown(() async {
    await closeTestStore(store);
    await out.delete(recursive: true);
  });

  test('sauvegarde puis restauration : tout est remplacé à l’identique', () async {
    final a = sampleActivity(start: DateTime.utc(2026, 1, 1), name: 'A');
    final b = sampleActivity(start: DateTime.utc(2026, 2, 1), name: 'B', sport: Sport.ride);
    await activities.save(a);
    await activities.save(b);
    final segment = await segments.create(a, 0, 10, 'Départ');
    await settings.setLastSport(Sport.ride);
    final before = await activities.list();
    final loadedA = await activities.load(a.id);

    final file = File('${out.path}/essai$backupExtension');
    final info = await backup.export(file);
    expect(info.activities, 2);
    expect((await backup.inspect(file)).activities, 2);

    // Changements après la sauvegarde : perdus à la restauration.
    await activities.delete(a.id);
    await activities.save(sampleActivity(start: DateTime.utc(2026, 3, 1), name: 'C'));
    await segments.delete(segment.id);
    await settings.setLastSport(Sport.walk);

    await backup.restore(file);
    expect(restored, 1);
    expect(await activities.list(), before);
    expect(await activities.load(a.id), loadedA);
    expect((await segments.list()).single.id, segment.id);
    expect(await segments.efforts(segment.id), hasLength(1));
    expect(await settings.lastSport(), Sport.ride);
    expect(store.tracksDir.listSync().map((f) => f.uri.pathSegments.last).toSet(), {
      '${a.id}.trk',
      '${b.id}.trk',
    });
    expect(Directory('${store.root.path}/restore.tmp').existsSync(), isFalse);
    expect(Directory('${store.root.path}/tracks.old').existsSync(), isFalse);
  });

  test('un fichier qui n’est pas une sauvegarde est refusé sans rien toucher', () async {
    await activities.save(sampleActivity());
    final junk = File('${out.path}/faux$backupExtension')..writeAsStringSync('pas un zip');
    await expectLater(backup.restore(junk), _refused(BackupError.notBackup));
    await expectLater(backup.inspect(junk), _refused(BackupError.notBackup));
    expect(await activities.count(), 1);
  });

  test('une sauvegarde d’une version plus récente est refusée', () async {
    final zip = Archive()
      ..addFile(
        ArchiveFile.string(
          'sillage.json',
          jsonEncode({
            'format': backupFormatVersion + 1,
            'schema': 1,
            'created': '2026-12-09T10:00:00.000Z',
            'activities': 0,
          }),
        ),
      )
      ..addFile(ArchiveFile.string('sillage.db', ''));
    final file = File('${out.path}/futur$backupExtension')
      ..writeAsBytesSync(ZipEncoder().encode(zip));
    await expectLater(backup.inspect(file), _refused(BackupError.tooRecent));
    await expectLater(backup.restore(file), _refused(BackupError.tooRecent));
  });

  test('tracés manquants : comptés à l’export et à la lecture, restaurés sans eux (1.8)', () async {
    final a = sampleActivity(start: DateTime.utc(2026, 1, 1), name: 'A');
    final b = sampleActivity(start: DateTime.utc(2026, 2, 1), name: 'B');
    final c = sampleActivity(start: DateTime.utc(2026, 3, 1), name: 'C');
    for (final x in [a, b, c]) {
      await activities.save(x);
    }
    File('${store.tracksDir.path}/${b.id}.trk').deleteSync();
    File('${store.tracksDir.path}/${c.id}.trk').deleteSync();
    final file = File('${out.path}/trous$backupExtension');
    final exported = await backup.export(file);
    expect((exported.activities, exported.tracks, exported.missingTracks), (3, 1, 2));
    final info = await backup.inspect(file);
    expect((info.activities, info.tracks, info.missingTracks), (3, 1, 2));
    await backup.restore(file);
    expect(await activities.count(), 3);
    expect((await activities.load(a.id))!.points, isNotEmpty);
    await expectLater(activities.load(b.id), throwsA(isA<FileSystemException>()));
  });

  test('sauvegarde complète : aucun tracé manquant', () async {
    await activities.save(sampleActivity());
    final file = File('${out.path}/pleine$backupExtension');
    await backup.export(file);
    final info = await backup.inspect(file);
    expect((info.tracks, info.missingTracks), (1, 0));
  });

  test('les chemins suspects d’une archive sont ignorés', () async {
    await activities.save(sampleActivity());
    final file = File('${out.path}/ok$backupExtension');
    await backup.export(file);
    final archive = ZipDecoder().decodeBytes(file.readAsBytesSync())
      ..addFile(ArchiveFile.string('../evade.txt', 'non'))
      ..addFile(ArchiveFile.string('tracks/../../evade2.txt', 'non'));
    file.writeAsBytesSync(ZipEncoder().encode(archive));
    await backup.restore(file);
    expect(File('${store.root.parent.path}/evade.txt').existsSync(), isFalse);
    expect(File('${store.root.path}/evade2.txt').existsSync(), isFalse);
    expect(await activities.count(), 1);
  });
}

Matcher _refused(BackupError error) =>
    throwsA(isA<BackupException>().having((e) => e.error, 'error', error));
