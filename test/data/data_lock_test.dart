// Verrou commun des données et curseur Garmin (S5, relecture S4 1.1 et 1.2) : la restauration
// attend la synchro en cours ; une synchro ne démarre pas pendant une restauration ou un
// import ; une sortie arrivée en retard sur Garmin est importée.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/backup.dart';
import 'package:sillage/data/data_lock.dart';
import 'package:sillage/data/garmin/garmin_api.dart';
import 'package:sillage/data/garmin/garmin_status.dart';
import 'package:sillage/data/garmin/garmin_sync.dart';
import 'package:sillage/data/garmin/key_vault.dart';
import 'package:sillage/data/importer.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_files.dart';
import '../support/fake_garmin.dart';

String _name(Activity a) => 'Sortie ${a.sport.name}';

void main() {
  group('DataLock', () {
    test('une tâche à la fois, dans l\'ordre ; réentrant ; tryRun refuse si occupé', () async {
      final lock = DataLock();
      final log = <String>[];
      final gate = Completer<void>();
      final first = lock.run(() async {
        log.add('a+');
        await gate.future;
        // Réentrant : une tâche du verrou en lance une autre sans attendre.
        await lock.run(() async => log.add('a/inner'));
        log.add('a-');
      });
      final second = lock.run(() async => log.add('b'));
      expect(await lock.tryRun(() async => 'c'), isNull);
      gate.complete();
      await Future.wait([first, second]);
      expect(log, ['a+', 'a/inner', 'a-', 'b']);
      expect(lock.busy, isFalse);
      expect(await lock.tryRun(() async => 'c'), 'c');
    });

    test('une erreur libère le verrou', () async {
      final lock = DataLock();
      await expectLater(lock.run(() async => throw StateError('x')), throwsStateError);
      expect(await lock.tryRun(() async => 1), 1);
    });
  });

  group('synchro Garmin et verrou', () {
    late SillageStore store;
    late ActivityRepository activities;
    late GarminStatusStore status;
    late FakeGarmin server;
    late DateTime now;

    GarminSync makeSync(http.Client client) => GarminSync(
      api: GarminApi(client: client, now: () => now),
      vault: MemoryKeyVault(testKey),
      status: status,
      importer: ActivityImporter(activities, worker: runInline),
      now: () => now,
      wait: (d) async {},
    );

    setUp(() async {
      now = DateTime.utc(2026, 12, 9, 20);
      store = await openTestStore();
      final settings = SettingsRepository(SqlKeyValueStore(store));
      activities = ActivityRepository(store, settings, worker: runInline);
      status = GarminStatusStore(SqlKeyValueStore(store));
      server = FakeGarmin(now: () => now);
    });
    tearDown(() => closeTestStore(store));

    test(
      'sortie arrivée en retard (départ avant le curseur) : importée à la synchro suivante',
      () async {
        final sync = makeSync(server.client);
        server.activities.add(
          summary(2, DateTime.utc(2026, 12, 9, 18), name: 'Vélo du soir', type: 'road_biking'),
        );
        server.files[2] = zipOf('velo_aller_retour_20km.fit');
        expect((await sync.sync(defaultName: _name)).added, 1);
        // La montre envoie plus tard la course du matin (07:00, avant le curseur de 18:00).
        server.activities.add(
          summary(1, DateTime.utc(2026, 12, 9, 7), name: 'Course du matin', type: 'running'),
        );
        server.files[1] = zipOf('course_portion_b.fit');
        now = now.add(const Duration(hours: 1));
        server.requests.clear();
        final r = await sync.sync(defaultName: _name);
        expect(r.added, 1);
        expect(server.on('/download-service/').map((q) => q.url.pathSegments.last), ['1']);
        expect((await activities.list()).map((a) => a.name), contains('Course du matin'));
        expect(await status.cursor(), DateTime.utc(2026, 12, 9, 18).millisecondsSinceEpoch);
        // Une 3e synchro ne retélécharge rien : les deux sont retenues.
        server.requests.clear();
        expect((await sync.sync(defaultName: _name)).added, 0);
        expect(server.on('/download-service/'), isEmpty);
      },
    );

    test('pas de synchro pendant un import ou une restauration : « occupé »', () async {
      final sync = makeSync(server.client);
      final gate = Completer<void>();
      final holding = store.lock.run(() => gate.future);
      final r = await sync.sync(defaultName: _name);
      expect(r.outcome, GarminSyncOutcome.busy);
      expect(server.requests, isEmpty);
      gate.complete();
      await holding;
    });

    test('restauration pendant une synchro : elle attend la fin, rien ne se mélange', () async {
      final backupFile = File(
        '${store.root.path}/../a_${DateTime.now().microsecondsSinceEpoch}.sillage',
      );
      addTearDown(() {
        if (backupFile.existsSync()) backupFile.deleteSync();
      });
      final backup = BackupService(store);
      await backup.export(backupFile); // état A : vide
      for (var i = 1; i <= 2; i++) {
        server.activities.add(
          summary(i, DateTime.utc(2026, 12, 9, 6 + i), name: 'Sortie $i', type: 'road_biking'),
        );
      }
      server.files[1] = zipOf('velo_aller_retour_20km.fit');
      server.files[2] = zipOf('course_portion_b.fit');
      final gate = Completer<void>();
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/activity/2')) await gate.future;
        final copy = http.Request(req.method, req.url)
          ..headers.addAll(req.headers)
          ..bodyBytes = req.bodyBytes;
        return http.Response.fromStream(await server.client.send(copy));
      });
      final running = makeSync(client).sync(defaultName: _name);
      await pumpEventQueue();
      var restored = false;
      final restoring = backup.restore(backupFile).then((_) => restored = true);
      await pumpEventQueue();
      expect(restored, isFalse, reason: 'la restauration attend la synchro');
      gate.complete();
      final r = await running;
      expect(r.outcome, GarminSyncOutcome.done);
      await restoring;
      // État restauré tel quel : ni sorties de la synchro, ni curseur avancé dans la base A.
      expect(await activities.list(), isEmpty);
      expect(await status.cursor(), isNull);
      // La synchro suivante reprend donc tout.
      final again = await makeSync(server.client).sync(defaultName: _name);
      expect(again.added, 2);
    });
  });
}
