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

import '../support/fake_files.dart';
import '../support/fake_garmin.dart';

// Clé personnelle Garmin : vérification, retrait, avertissement d'expiration, aucune fuite.
// La synchro elle-même : garmin_sync_test.dart.

void main() {
  late SillageStore store;
  late ActivityRepository activities;
  late GarminStatusStore status;
  late MemoryKeyVault vault;
  late FakeGarmin server;
  late GarminSync sync;
  late DateTime now;

  setUp(() async {
    now = DateTime.utc(2026, 12, 9, 8);
    store = await openTestStore();
    final settings = SettingsRepository(SqlKeyValueStore(store));
    activities = ActivityRepository(store, settings, worker: runInline);
    status = GarminStatusStore(SqlKeyValueStore(store));
    vault = MemoryKeyVault(testKey);
    server = FakeGarmin(now: () => now);
    sync = GarminSync(
      api: GarminApi(client: server.client, now: () => now),
      vault: vault,
      status: status,
      importer: ActivityImporter(activities, worker: runInline),
      now: () => now,
      wait: (_) async {},
    );
  });
  tearDown(() => closeTestStore(store));

  Future<GarminSyncResult> run() => sync.sync(defaultName: (a) => 'Sortie ${a.sport.name}');

  /// Course (FIT de la portion B) partie à [start].
  void addRun(int id, DateTime start, {String? name}) {
    server.activities.add(summary(id, start, name: name, type: 'running', polyline: true));
    server.files[id] = zipOf('course_portion_b.fit');
  }

  test('vérifier : une clé refusée n\'est pas rangée ; acceptée, elle l\'est', () async {
    vault.key = null;
    await expectLater(
      sync.verify('fausse'),
      throwsA(isA<GarminException>().having((e) => e.error, 'error', GarminError.keyRefused)),
    );
    expect(vault.key, isNull);
    server.tokenLife = const Duration(days: 1, hours: -14); // clé qui expire dans 10 h
    await sync.verify(' $testKey ');
    expect(vault.key, testKey);
    final s = await status.read();
    expect(s.keyExpiry, now.add(const Duration(hours: 10)));
    expect(s.keyExpiryFromApi, isTrue);
    await sync.removeKey();
    expect(vault.key, isNull);
    expect((await status.read()).keyExpiry, isNull);
  });

  test('avertissement 14 jours avant l\'expiration, une fois par jour', () async {
    await sync.setKeyExpiry(now.add(const Duration(days: 20)));
    expect(await sync.expiryToWarn(), isNull);
    now = now.add(const Duration(days: 7));
    expect(await sync.expiryToWarn(), isNotNull);
    expect(await sync.expiryToWarn(), isNull);
    now = now.add(const Duration(days: 1));
    expect(await sync.expiryToWarn(), isNotNull);
  });

  test('la clé ne fuit nulle part : erreurs, état, base, journal', () async {
    final printed = <String>[];
    final seen = <String>[];
    await runZoned(() async {
      addRun(1, now.subtract(const Duration(hours: 5)), name: 'Sortie');
      server.script
        ..add(('/token', () => http.Response('{"key":"$testKey"}', 401)))
        ..add((
          '/search/activities',
          () => http.Response('', 429, headers: {'retry-after': '3600'}),
        ));
      for (var i = 0; i < 3; i++) {
        final r = await run();
        seen.add('${r.error} ${r.issues}');
        now = now.add(const Duration(hours: 2));
      }
      try {
        await sync.verify('autre-$testKey');
      } on GarminException catch (e) {
        seen.add('$e');
      }
      seen.add('${await sync.verify()}');
    }, zoneSpecification: ZoneSpecification(print: (_, _, _, line) => printed.add(line)));
    final rows = await store.db.query('settings');
    final names = (await activities.list()).map((a) => a.name);
    final everything = [
      ...printed,
      ...seen,
      ...names,
      for (final r in rows) '${r['key']}=${r['value']}',
    ];
    expect(everything.where((s) => s.contains(testKey) || s.contains('SIGNATURE')), isEmpty);
    for (final r in server.requests) {
      expect(r.url.toString(), isNot(contains(testKey)));
      if (!r.url.path.endsWith('/token')) {
        expect(r.headers['Authorization'], isNot(contains(testKey)));
      }
    }
    expect(server.tokens, isNotEmpty);
  });
}
