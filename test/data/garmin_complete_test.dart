import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/garmin/garmin_api.dart';
import 'package:sillage/data/garmin/garmin_status.dart';
import 'package:sillage/data/garmin/garmin_sync.dart';
import 'package:sillage/data/garmin/key_vault.dart';
import 'package:sillage/data/garmin_outings.dart';
import 'package:sillage/data/importer.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_files.dart';
import '../support/fake_garmin.dart';

void main() {
  late SillageStore store;
  late ActivityRepository activities;
  late FakeGarmin server;
  late GarminSync sync;
  final now = DateTime.utc(2026, 12, 18, 8);
  // Départ réel du FIT d'essai : la sortie rangée est retrouvée par son heure.
  final start = DateTime.utc(2026, 11, 14, 8);

  setUp(() async {
    store = await openTestStore();
    activities = ActivityRepository(
      store,
      SettingsRepository(SqlKeyValueStore(store)),
      worker: runInline,
    );
    server = FakeGarmin(now: () => now);
    sync = GarminSync(
      api: GarminApi(client: server.client, now: () => now),
      vault: MemoryKeyVault(testKey),
      status: GarminStatusStore(SqlKeyValueStore(store)),
      importer: ActivityImporter(activities, worker: runInline),
      now: () => now,
      wait: (_) async {},
    );
  });
  tearDown(() => closeTestStore(store));

  Future<GarminSyncResult> run() => sync.sync(defaultName: (a) => 'Sortie');

  /// Sortie Garmin d'avant S6 : renommée et au sport corrigé par Pierre, sans chiffres.
  Future<String> addOld() async {
    final old = sampleActivity(name: 'Mon tour', sport: Sport.walk, start: start);
    await activities.save(old.copyWith(source: ActivitySource.garmin), autoPause: false);
    return old.id;
  }

  void serve() {
    server.activities.add({
      ...summary(7, start, name: 'Amiens Course', type: 'running', polyline: true),
      'vO2MaxValue': 49.0,
    });
    server.files[7] = zipOf('course_portion_b.fit');
  }

  test('sortie d’avant S6 : relue une fois ; identifiant, nom et sport gardés', () async {
    final id = await addOld();
    serve();
    final changes = <void>[];
    final listening = activities.changes.listen(changes.add);
    final result = await run();
    await listening.cancel();
    expect((result.outcome, result.completed, result.added), (GarminSyncOutcome.done, 1, 0));
    expect(changes, hasLength(1));
    final a = (await activities.load(id))!;
    expect((a.name, a.sport, a.source), ('Mon tour', Sport.walk, ActivitySource.garmin));
    expect(a.watch!.vo2max, 49);
    expect(a.points.length, greaterThan(900)); // tracé du fichier, pas l'ancien
    expect(await activities.count(), 1);
    final row = (await store.db.query('activities', columns: ['auto_pause'])).single;
    expect(row['auto_pause'], 0);

    final downloads = server.on('/download-service').length;
    expect((await run()).completed, 0);
    expect(server.on('/download-service').length, downloads);
  });

  test('sortie disparue de Garmin : laissée telle quelle, plus redemandée', () async {
    final id = await addOld();
    await run();
    expect(await activities.withoutWatchData(), isEmpty);
    expect((await activities.load(id))!.points.length, lessThan(200));
  });

  test('coupure pendant la relecture : la synchro réussit, nouvel essai ensuite', () async {
    await addOld();
    serve();
    server.script.add(('/download-service', () => throw http.ClientException('coupé')));
    final result = await run();
    expect((result.outcome, result.completed), (GarminSyncOutcome.done, 0));
    expect(await activities.withoutWatchData(), hasLength(1));
    expect((await run()).completed, 1);
  });

  test('nouvelle sortie Garmin : chiffres de la montre dès l’import', () async {
    final fresh = now.subtract(const Duration(days: 1));
    server.activities.add({...summary(8, fresh, type: 'running'), 'vO2MaxValue': 50});
    server.files[8] = zipOf('course_portion_b.fit');
    expect((await run()).added, 1);
    final saved = (await activities.list()).single;
    expect((await activities.load(saved.id))!.watch!.vo2max, 50);
    expect(await activities.withoutWatchData(), isEmpty);
  });
}
