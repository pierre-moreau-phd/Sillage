// Réglage de pause automatique de l'enregistrement gardé avec l'activité (S5, relecture S4
// 3.3) ; une sortie rangée deux fois depuis le même journal n'est pas doublée (1.6).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/migrations.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/recorder_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_files.dart';
import '../support/fake_record.dart';

void main() {
  late SillageStore store;
  late SettingsRepository settings;
  late ActivityRepository activities;
  late FakeLocation location;
  late DateTime now;

  setUp(() async {
    store = await openTestStore();
    settings = SettingsRepository(SqlKeyValueStore(store));
    activities = ActivityRepository(store, settings, worker: runInline);
    location = FakeLocation();
    now = DateTime.utc(2026, 12, 1, 8, 59, 55);
  });
  tearDown(() => closeTestStore(store));

  RecorderService recorder() => RecorderService(
    location: location,
    journalFile: store.journalFile,
    autoPause: settings.autoPause,
    clock: () => now,
  );

  /// Course de 60 s à 3 m/s, arrêt de 60 s, puis 60 s encore.
  Future<void> ride(RecorderService r) async {
    var x = 0.0;
    for (var t = 0; t <= 180; t++) {
      if (t <= 60 || t > 120) x += 3;
      final p = testPoint(t, x);
      now = p.time.add(const Duration(milliseconds: 200));
      location.recordingController.add(p);
      await pumpEventQueue(times: 2);
    }
  }

  Future<int?> storedAutoPause(String id) async =>
      (await store.db.query(
            'activities',
            columns: ['auto_pause'],
            where: 'id = ?',
            whereArgs: [id],
          )).single['auto_pause']
          as int?;

  test('pause automatique coupée en cours de route : rangée avec celle du Départ', () async {
    await settings.setAutoPause(true);
    final r = recorder();
    await r.start(Sport.run);
    await ride(r);
    await settings.setAutoPause(false); // changé pendant la sortie
    final a = (await r.finish())!;
    final finishMoving = r.snapshot.moving;
    expect(r.recordingAutoPause, isTrue);
    await activities.save(a, autoPause: r.recordingAutoPause);
    final stats = (await activities.stats(a.id))!;
    // Mêmes chiffres que l'écran de fin : l'arrêt de 60 s est retiré dans les deux.
    expect(stats.moving, closeTo(finishMoving, 1e-6));
    expect(stats.moving, lessThan(150));
    expect(await storedAutoPause(a.id), 1);
  });

  test(
    'sortie rangée, arrêt brutal avant l\'effacement du journal, rangée encore : une seule',
    () async {
      final r = recorder();
      await r.start(Sport.run);
      await ride(r);
      final a = (await r.finish())!;
      await activities.save(a, autoPause: r.recordingAutoPause);
      // L'application est tuée ici : le journal reste. Au relancement : « L'enregistrer telle quelle ».
      final again = recorder().finishPending()!;
      expect(again.id, a.id);
      await activities.save(again);
      expect(await activities.count(), 1);
    },
  );

  test('import : réglage du moment rangé avec l\'activité', () async {
    await settings.setAutoPause(false);
    final a = sampleActivity();
    await activities.save(a);
    expect(await storedAutoPause(a.id), 0);
    expect(File('${store.root.path}/tracks/${a.id}.trk').existsSync(), isTrue);
  });

  test('base du schéma 1 : migrée, activités gardées, pause automatique inconnue (null)', () async {
    final dir = await Directory.systemTemp.createTemp('sillage_v1_');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/sillage.db';
    final v1 = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          for (final sql in migrations.first) {
            await db.execute(sql);
          }
        },
      ),
    );
    await v1.insert('activities', {
      'id': 'a1',
      'sport': 'run',
      'name': 'Ancienne',
      'start': 0,
      'source': 'record',
      'pauses': '[]',
      'distance': 1000.0,
      'moving': 300.0,
      'elevation_gain': null,
      'avg_speed': 3.3,
      'point_count': 2,
      'stats': '{}',
    });
    await v1.close();
    final db = await openSillageDatabase(databaseFactoryFfi, path);
    final row = (await db.query('activities')).single;
    expect(row['name'], 'Ancienne');
    expect(row['auto_pause'], isNull);
    expect((await db.rawQuery('PRAGMA user_version')).single.values.single, schemaVersion);
    await db.close();
  });
}
