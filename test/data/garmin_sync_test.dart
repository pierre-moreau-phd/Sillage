import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/garmin/garmin_api.dart';
import 'package:sillage/data/garmin/garmin_status.dart';
import 'package:sillage/data/garmin/garmin_sync.dart';
import 'package:sillage/data/garmin/key_vault.dart';
import 'package:sillage/data/import_report.dart';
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
  late MemoryKeyVault vault;
  late FakeGarmin server;
  late GarminSync sync;
  late DateTime now;
  late List<Duration> waits;

  setUp(() async {
    now = DateTime.utc(2026, 12, 9, 8);
    waits = [];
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
      wait: (d) async => waits.add(d),
    );
  });
  tearDown(() => closeTestStore(store));

  Future<GarminSyncResult> run() => sync.sync(defaultName: _name);

  /// Course (FIT de la portion B) partie à [start].
  void addRun(int id, DateTime start, {String? name, String? type = 'running'}) {
    server.activities.add(summary(id, start, name: name, type: type, polyline: true));
    server.files[id] = zipOf('course_portion_b.fit');
  }

  test('première synchro : jeton, sortie importée avec nom, sport, tracé et cardio', () async {
    addRun(1, now.subtract(const Duration(days: 2)), name: 'Tour du lac', type: 'trail_running');
    final result = await run();
    expect(result.outcome, GarminSyncOutcome.done);
    expect(result.added, 1);
    expect(server.on('/token').single.method, 'POST');
    final search = server.on('/search/activities').single.url.queryParameters;
    expect(search['startDate'], '2026-11-08'); // 30 jours + 1 de marge, jour local
    expect(search['sortOrder'], 'asc');
    final saved = (await activities.list()).single;
    expect(saved.name, 'Tour du lac');
    expect(saved.sport, Sport.run);
    final full = (await activities.load(saved.id))!;
    expect(full.points.length, greaterThan(900));
    expect(full.points.where((p) => p.hr != null), isNotEmpty);
    final s = await status.read();
    expect(s.lastSync, now);
    expect(s.added, 1);
    expect(s.error, isNull);
  });

  test('curseur : la synchro suivante ne télécharge que les nouvelles sorties', () async {
    final first = now.subtract(const Duration(days: 1));
    addRun(1, first, name: 'Avant');
    await run();
    expect(await status.cursor(), first.millisecondsSinceEpoch);

    now = now.add(const Duration(hours: 2));
    server.activities.add(
      summary(2, now.subtract(const Duration(hours: 1)), name: 'Vélo', type: 'road_biking'),
    );
    server.files[2] = zipOf('velo_aller_retour_20km.fit');
    server.requests.clear();
    final result = await run();
    expect(result.added, 1);
    expect(server.on('/download-service/').map((r) => r.url.pathSegments.last), ['2']);
    expect(server.on('/token'), isEmpty, reason: 'jeton gardé en mémoire');
    expect(server.on('/search/activities').single.url.queryParameters['startDate'], '2026-12-07');
    expect((await activities.list()).map((a) => a.sport), unorderedEquals([Sport.ride, Sport.run]));
  });

  test(
    'pagination : pages de 20 jusqu\'à une page incomplète ; séances sans tracé ignorées',
    () async {
      for (var i = 0; i < 24; i++) {
        server.activities.add(
          summary(
            100 + i,
            now.subtract(Duration(hours: 30 - i)),
            type: 'strength_training',
            polyline: false,
          ),
        );
      }
      addRun(200, now.subtract(const Duration(hours: 2)));
      final result = await run();
      expect(server.on('/search/activities').map((r) => r.url.queryParameters['start']), [
        '0',
        '20',
      ]);
      expect(result.noTrack, 24);
      expect(result.added, 1);
      expect(server.on('/download-service/'), hasLength(1));
      expect((await status.read()).noTrack, 24);
    },
  );

  test('doublon déjà dans Sillage : ignoré, le curseur avance', () async {
    await ActivityImporter(
      activities,
      worker: runInline,
    ).importFiles([File('$fixtures/course_portion_b.fit')], defaultName: _name);
    addRun(1, now.subtract(const Duration(hours: 3)));
    final result = await run();
    expect(result.added, 0);
    expect(result.skipped, 1);
    expect(await activities.count(), 1);
    expect(await status.cursor(), isNotNull);
  });

  test('FIT sans position : refusé avec la raison du lecteur, sans arrêter la synchro', () async {
    server.activities.add(summary(1, now.subtract(const Duration(hours: 5)), name: 'Tapis'));
    server.files[1] = zipOf('tapis_sans_gps.fit');
    addRun(2, now.subtract(const Duration(hours: 4)));
    final result = await run();
    expect(result.outcome, GarminSyncOutcome.done);
    expect(result.added, 1);
    expect(result.issues.single.file, 'Tapis');
    expect(result.issues.single.kind, ImportIssueKind.invalid);
    expect(result.issues.single.detail, contains('aucune position GPS'));
    expect((await status.read()).failed, 1);
  });

  test('type inconnu : sport du FIT ; fichier introuvable : signalé', () async {
    addRun(1, now.subtract(const Duration(hours: 5)), type: 'kayaking_v2');
    server.activities.add(summary(2, now.subtract(const Duration(hours: 4)), name: 'Perdue'));
    final result = await run();
    expect((await activities.list()).single.sport, Sport.run);
    expect(result.issues.single.kind, ImportIssueKind.unavailable);
  });

  test('clé refusée : échec retenu, plus de synchro à l\'ouverture tant qu\'elle reste', () async {
    vault.key = 'mauvaise-cle';
    final result = await run();
    expect(result.outcome, GarminSyncOutcome.failed);
    expect(result.error, GarminError.keyRefused);
    expect((await status.read()).error, GarminError.keyRefused);
    now = now.add(const Duration(hours: 1));
    expect(await sync.syncIfDue(defaultName: _name), isNull);
    expect(server.on('/token'), hasLength(1));
  });

  test('jeton refusé en cours de route : un nouvel échange, puis un seul essai', () async {
    addRun(1, now.subtract(const Duration(hours: 5)));
    server.script.add(('/search/activities', () => http.Response('', 401)));
    expect((await run()).added, 1);
    expect(server.on('/token'), hasLength(2));

    server.requests.clear();
    now = now.add(const Duration(minutes: 20));
    server.script
      ..add(('/search/activities', () => http.Response('', 401)))
      ..add(('/search/activities', () => http.Response('', 401)));
    final result = await run();
    expect(result.error, GarminError.keyRefused);
    expect(server.on('/search/activities'), hasLength(2));
  });

  test('jeton gardé jusqu\'à une heure de sa fin, puis redemandé', () async {
    await run();
    now = now.add(const Duration(hours: 22, minutes: 50));
    await run();
    expect(server.on('/token'), hasLength(1));
    now = now.add(const Duration(minutes: 20));
    await run();
    expect(server.on('/token'), hasLength(2));
  });

  test('limite de débit : Retry-After respecté, court → attente, long → arrêt', () async {
    addRun(1, now.subtract(const Duration(hours: 5)));
    server.script.add((
      '/search/activities',
      () => http.Response('', 429, headers: {'retry-after': '5'}),
    ));
    expect((await run()).added, 1);
    expect(waits, [const Duration(seconds: 5)]);

    now = now.add(const Duration(hours: 1));
    server.script.add((
      '/search/activities',
      () => http.Response('', 429, headers: {'retry-after': '600'}),
    ));
    final limited = await run();
    expect(limited.error, GarminError.rateLimited);
    expect((await status.read()).retryAt, now.add(const Duration(minutes: 10)));
    server.requests.clear();
    now = now.add(const Duration(minutes: 9));
    expect((await run()).outcome, GarminSyncOutcome.waiting);
    expect(server.requests, isEmpty);
    now = now.add(const Duration(minutes: 2));
    expect((await run()).outcome, GarminSyncOutcome.done);
  });

  test('réseau absent : échec retenu, l\'appel suivant repart du même curseur', () async {
    final offline = GarminSync(
      api: GarminApi(client: _Offline(), now: () => now),
      vault: vault,
      status: status,
      importer: ActivityImporter(activities, worker: runInline),
      now: () => now,
    );
    final result = await offline.sync(defaultName: _name);
    expect(result.error, GarminError.network);
    expect(await status.cursor(), isNull);
    expect((await status.read()).error, GarminError.network);
  });

  test('à l\'ouverture : sans clé rien, puis une synchro au plus toutes les 15 min', () async {
    vault.key = null;
    expect(await sync.syncIfDue(defaultName: _name), isNull);
    vault.key = testKey;
    expect(await sync.syncIfDue(defaultName: _name), isNotNull);
    now = now.add(const Duration(minutes: 10));
    expect(await sync.syncIfDue(defaultName: _name), isNull);
    now = now.add(const Duration(minutes: 6));
    expect(await sync.syncIfDue(defaultName: _name), isNotNull);
  });

  test('deux demandes simultanées : une seule synchro', () async {
    addRun(1, now.subtract(const Duration(hours: 5)));
    final both = await Future.wait([run(), run()]);
    expect(identical(both[0], both[1]), isTrue);
    expect(server.on('/search/activities'), hasLength(1));
  });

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

/// Client sans réseau : chaque requête échoue comme une recherche DNS impossible.
class _Offline extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Future.error(const SocketException('Failed host lookup'));
}
