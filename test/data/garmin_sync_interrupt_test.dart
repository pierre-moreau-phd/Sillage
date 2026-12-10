// Synchro Garmin face aux interruptions (S5) : clé retirée en cours, erreur de Sillage.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sillage/data/activity_repository.dart';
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
  late SillageStore store;
  late ActivityRepository activities;
  late GarminStatusStore status;
  late FakeGarmin server;
  late GarminSync sync;
  final now = DateTime.utc(2026, 12, 9, 8);

  setUp(() async {
    store = await openTestStore();
    activities = ActivityRepository(
      store,
      SettingsRepository(SqlKeyValueStore(store)),
      worker: runInline,
    );
    status = GarminStatusStore(SqlKeyValueStore(store));
    server = FakeGarmin(now: () => now);
    sync = GarminSync(
      api: GarminApi(client: server.client, now: () => now),
      vault: MemoryKeyVault(testKey),
      status: status,
      importer: ActivityImporter(activities, worker: runInline),
      now: () => now,
      wait: (_) async {},
    );
  });
  tearDown(() => closeTestStore(store));

  Future<GarminSyncResult> run() => sync.sync(defaultName: _name);

  void addRun(int id, DateTime start) {
    server.activities.add(summary(id, start, type: 'running', polyline: true));
    server.files[id] = zipOf('course_portion_b.fit');
  }

  test(
    'clé retirée pendant la synchro : arrêt avant la sortie suivante (relecture S4 5.7)',
    () async {
      addRun(1, now.subtract(const Duration(hours: 5)));
      addRun(2, now.subtract(const Duration(hours: 3)));
      server.script.add((
        '/download-service/files/activity/1',
        () {
          unawaited(sync.removeKey()); // pendant le premier téléchargement
          return http.Response.bytes(server.files[1]!, 200);
        },
      ));
      final result = await run();
      expect(result.outcome, GarminSyncOutcome.noKey);
      expect(server.on('/download-service/files/activity/2'), isEmpty);
      expect((await status.read()).lastSync, isNull); // pas de « synchro réussie »
    },
  );

  test('erreur de Sillage (coffre illisible) : échec rangé, pas d\'exception (5.6)', () async {
    final broken = GarminSync(
      api: GarminApi(client: server.client, now: () => now),
      vault: _BrokenVault(),
      status: status,
      importer: ActivityImporter(activities, worker: runInline),
      now: () => now,
    );
    final result = await broken.sync(defaultName: _name);
    expect(result.outcome, GarminSyncOutcome.failed);
    expect(result.error, GarminError.local);
    expect((await status.read()).error, GarminError.local);
  });
}

/// Coffre en erreur (Keystore abîmé).
class _BrokenVault implements KeyVault {
  @override
  Future<String?> read() => Future.error(StateError('coffre illisible'));

  @override
  Future<void> write(String key) => Future.error(StateError('coffre illisible'));

  @override
  Future<void> delete() async {}
}
