import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/garmin/garmin_api.dart';
import 'package:sillage/data/garmin/garmin_history.dart';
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

void main() {
  late SillageStore store;
  late ActivityRepository activities;
  late GarminStatusStore status;
  late FakeGarmin server;
  late GarminSync sync;
  late List<Duration> waits;
  final now = DateTime.utc(2026, 12, 18, 8);

  setUp(() async {
    waits = [];
    store = await openTestStore();
    final settings = SettingsRepository(SqlKeyValueStore(store));
    // Chaque fichier d'essai a le même départ : le départ rangé est décalé par le lecteur.
    activities = ActivityRepository(store, settings, worker: runInline);
    status = GarminStatusStore(SqlKeyValueStore(store));
    server = FakeGarmin(now: () => now);
    sync = GarminSync(
      api: GarminApi(client: server.client, now: () => now),
      vault: MemoryKeyVault(testKey),
      status: status,
      importer: ActivityImporter(activities, worker: runInline, parse: _parse),
      now: () => now,
      wait: (d) async => waits.add(d),
    );
    _starts.clear();
  });
  tearDown(() => closeTestStore(store));

  Future<GarminSyncResult> history() => sync.importHistory(defaultName: (_) => 'Sortie');

  DateTime day(int n) => DateTime.utc(2026, 1, n, 8);

  void addRun(int id, DateTime start, {bool located = true, String type = 'running'}) {
    server.activities.add({
      ...summary(id, start, name: 'Course $id', type: type),
      if (located) 'startLatitude': 49.9,
      'elapsedDuration': 1800,
    });
    server.files[id] = zipOf('course_portion_b.fit');
    _starts[id] = start;
  }

  List<String> downloads() => [
    for (final r in server.on('/download-service')) r.url.path.split('/').last,
  ];

  test('tout l’historique, du plus récent au plus ancien, sans les séances sans tracé', () async {
    for (var i = 1; i <= 5; i++) {
      addRun(i, day(i));
    }
    addRun(6, day(6), located: false, type: 'strength_training');
    final steps = <(int, int)?>{};
    final listening = sync.changes.listen((_) => steps.add(sync.history.progress));
    final result = await history();
    await listening.cancel();
    expect((result.outcome, result.added, result.error), (GarminSyncOutcome.done, 5, null));
    expect(downloads(), ['5', '4', '3', '2', '1']);
    expect(steps, containsAll([(0, 5), (4, 5)]));
    expect(sync.history.running, isFalse);
    final s = await status.read();
    expect((s.historyAt, s.historyLeft), (now, 0));
    expect(waits, List.filled(4, GarminHistory.pace)); // cadence entre deux fichiers

    expect((await history()).added, 0); // rien à refaire
    expect(downloads(), hasLength(5));
  });

  test('sorties déjà là : ni retéléchargées ni doublées', () async {
    addRun(1, day(1));
    addRun(2, day(2));
    addRun(3, day(3));
    final known = sampleActivity(start: day(2).add(const Duration(seconds: 83)), sport: Sport.walk);
    await activities.save(known.copyWith(source: ActivitySource.garmin)); // sport corrigé
    await activities.save(sampleActivity(start: day(3))); // enregistrée au téléphone
    expect((await history()).added, 1);
    expect(downloads(), ['1']);
    expect(await activities.count(), 3);
  });

  test('limite de débit : attend une minute, puis reprend la même sortie', () async {
    addRun(1, day(1));
    server.script.add(('/download-service', () => http.Response('', 429)));
    expect((await history()).added, 1);
    expect(waits, [GarminHistory.pause]);
  });

  test(
    'limite de débit qui dure : s’arrête, dit ce qui reste, et attend avant de reprendre',
    () async {
      addRun(1, day(1));
      addRun(2, day(2));
      addRun(3, day(3));
      final answers = [for (var i = 0; i <= GarminHistory.retries; i++) http.Response('', 429)];
      // La première passe ; les suivantes sont refusées.
      server.script.add(('/download-service', () => http.Response.bytes(server.files[3]!, 200)));
      for (final r in answers) {
        server.script.add(('/download-service', () => r));
      }
      final result = await history();
      expect((result.outcome, result.added), (GarminSyncOutcome.failed, 1));
      final s = await status.read();
      expect((s.historyLeft, s.error), (2, GarminError.rateLimited));
      expect((await history()).outcome, GarminSyncOutcome.waiting);
    },
  );

  test('coupure du réseau : ce qui est importé reste, la reprise finit le travail', () async {
    for (var i = 1; i <= 3; i++) {
      addRun(i, day(i));
    }
    server.script
      ..add(('/download-service', () => http.Response.bytes(server.files[3]!, 200)))
      ..add(('/download-service', () => throw http.ClientException('coupé')));
    final cut = await history();
    expect((cut.added, cut.error), (1, GarminError.network));
    expect((await status.read()).historyLeft, 2);
    expect((await history()).added, 2);
    expect((await status.read()).historyLeft, 0);
    expect(await activities.count(), 3);
  });

  test('arrêt demandé : la sortie en cours finit, pas de synchro pendant ce temps', () async {
    for (var i = 1; i <= 4; i++) {
      addRun(i, day(i));
    }
    GarminSyncResult? during;
    final listening = sync.changes.listen((_) async {
      if (sync.history.progress?.$1 != 1 || during != null) return;
      during = const GarminSyncResult(GarminSyncOutcome.noKey);
      during = await sync.sync(defaultName: (_) => '');
      sync.history.stop();
    });
    final result = await history();
    await listening.cancel();
    expect(during!.outcome, GarminSyncOutcome.busy);
    expect(result.added, inInclusiveRange(1, 3));
    expect((await status.read()).historyLeft, 4 - result.added);
  });

  test('sans clé : rien', () async {
    await sync.removeKey();
    expect((await history()).outcome, GarminSyncOutcome.noKey);
    expect(server.requests, isEmpty);
  });
}

final _starts = <int, DateTime>{};

/// Vrai lecteur, départ déplacé à celui annoncé par la liste (`garmin-<id>.fit`).
Activity _parse(String fileName, List<int> bytes, {Sport? sport}) {
  final id = int.parse(RegExp(r'\d+').firstMatch(fileName)!.group(0)!);
  final a = sampleActivity(start: _starts[id], sport: sport ?? Sport.run);
  return a.copyWith(source: ActivitySource.fit);
}
