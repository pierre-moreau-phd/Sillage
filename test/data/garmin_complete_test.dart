import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/garmin/garmin_activity.dart';
import 'package:sillage/data/garmin/garmin_api.dart';
import 'package:sillage/data/garmin/garmin_complete.dart';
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

  void serve({Duration before = Duration.zero}) {
    server.activities.add({
      ...summary(
        7,
        start.subtract(before),
        name: 'Course du matin',
        type: 'running',
        polyline: true,
      ),
      'vO2MaxValue': 49.0,
      'elapsedDuration': 925.0,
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

  test(
    'sortie lue par la 0.2.0 : relue pour la distance, chiffres gardés si elle a disparu',
    () async {
      final old = sampleActivity(start: start);
      await activities.save(
        old.copyWith(
          source: ActivitySource.garmin,
          watch: const WatchData(calories: 394, hrZoneBounds: [100, 120], hrZoneSeconds: [60]),
        ),
      );
      expect(await activities.toReread(), hasLength(1));
      await run(); // absente de la liste Garmin
      expect(await activities.toReread(), isEmpty);
      final watch = (await activities.load(old.id))!.watch!;
      expect(watch.calories, 394);
      expect(watch.hrZoneBounds, [100, 120]);
    },
  );

  test('sortie lue par la 0.3.0 : dénivelé de Garmin ajouté sans retélécharger', () async {
    serve();
    server.activities.single.addAll({'elevationGain': 32.4, 'elevationLoss': 42.1});
    final old = sampleActivity(name: 'Mon tour', start: start);
    await activities.save(
      old.copyWith(
        source: ActivitySource.garmin,
        watch: const WatchData(calories: 394, leadSeconds: 83, reader: 2),
      ),
    );
    final before = (await activities.stats(old.id))!;
    expect(before.elevationGain, isNot(32.4));
    final result = await run();
    expect((result.completed, server.on('/download-service').length), (1, 0));
    final a = (await activities.load(old.id))!, stats = (await activities.stats(old.id))!;
    expect((a.name, a.points.length), ('Mon tour', old.points.length));
    expect((a.watch!.calories, a.watch!.leadSeconds, a.watch!.vo2max), (394, 83, 49));
    expect((stats.elevationGain, stats.elevationLoss), (32.4, 42.1));
    expect(stats, computeStats(a)); // rien d'autre n'a bougé : comme une sortie recalculée
    expect((await activities.list()).single.elevationGain, 32.4);
    expect((await run()).completed, 0);
  });

  test('résumé sans dénivelé : celui de Sillage reste', () async {
    serve();
    final old = sampleActivity(start: start);
    await activities.save(
      old.copyWith(source: ActivitySource.garmin, watch: const WatchData(reader: 2)),
    );
    final before = (await activities.stats(old.id))!;
    expect((await run()).completed, 1);
    expect(await activities.stats(old.id), before);
  });

  test('chrono lancé 83 s avant le signal GPS : sortie retrouvée quand même', () async {
    await addOld();
    serve(before: const Duration(seconds: 83));
    expect((await run()).completed, 1);
  });

  test('rapprochement : pendant l’activité, la dernière partie, jamais une autre', () {
    GarminActivity at(int id, int minutes, {int? lasts}) => GarminActivity(
      id: id,
      start: start.add(Duration(minutes: minutes)),
      elapsed: lasts == null ? null : Duration(minutes: lasts),
    );
    final listed = [at(1, -60, lasts: 30), at(2, -25, lasts: 30), at(3, -2, lasts: 40), at(4, 5)];
    expect(matchingActivity(start, listed)!.id, 3);
    expect(matchingActivity(start, listed.take(1).toList()), isNull);
    expect(matchingActivity(start, [at(4, 5)]), isNull);
    expect(matchingActivity(start, [at(5, 0)])!.id, 5);
  });

  test('sortie disparue de Garmin : laissée telle quelle, plus redemandée', () async {
    final id = await addOld();
    await run();
    expect(await activities.toReread(), isEmpty);
    expect((await activities.load(id))!.points.length, lessThan(200));
  });

  test('coupure pendant la relecture : la synchro réussit, nouvel essai ensuite', () async {
    await addOld();
    serve();
    server.script.add(('/download-service', () => throw http.ClientException('coupé')));
    final result = await run();
    expect((result.outcome, result.completed), (GarminSyncOutcome.done, 0));
    expect(await activities.toReread(), hasLength(1));
    expect((await run()).completed, 1);
  });

  test('nouvelle sortie Garmin : chiffres de la montre dès l’import', () async {
    final fresh = now.subtract(const Duration(days: 1));
    server.activities.add({
      ...summary(8, fresh, type: 'running'),
      'vO2MaxValue': 50,
      'elevationGain': 0,
      'elevationLoss': 12,
    });
    server.files[8] = zipOf('course_portion_b.fit');
    expect((await run()).added, 1);
    final saved = (await activities.list()).single;
    expect((await activities.load(saved.id))!.watch!.vo2max, 50);
    expect(saved.elevationGain, 0); // parcours plat : zéro donné par Garmin, pas « inconnu »
    expect(await activities.toReread(), isEmpty);
  });
}
