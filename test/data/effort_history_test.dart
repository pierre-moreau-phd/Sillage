import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/effort_history.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_files.dart';

void main() {
  late SillageStore store;
  late ActivityRepository repo;

  setUp(() async {
    store = await openTestStore();
    repo = ActivityRepository(store, SettingsRepository(MemoryKeyValueStore()), worker: runInline);
  });
  tearDown(() => closeTestStore(store));

  /// Activité de [n] points à 1 Hz, vers l'est à [speed] m/s.
  Activity run(DateTime start, double speed, {Sport sport = Sport.run, int n = 700}) => Activity(
    id: newId(),
    sport: sport,
    name: 'Essai',
    start: start,
    points: [
      for (var i = 0; i < n; i++)
        TrackPoint(
          time: start.add(Duration(seconds: i)),
          lat: 48.834,
          lon: 2.44 + i * speed / 73300,
          ele: 40,
        ),
    ],
    source: ActivitySource.record,
  );

  test('meilleurs temps des sorties antérieures du même sport : ceux des statistiques', () async {
    final d0 = DateTime.utc(2026, 11, 2, 7);
    final slow = await repo.save(run(d0, 3));
    final fast = await repo.save(run(d0.add(const Duration(days: 1)), 4));
    await repo.save(run(d0.add(const Duration(days: 2)), 5)); // après : ignorée
    await repo.save(run(d0, 6, sport: Sport.walk)); // autre sport : ignorée
    final at = d0.add(const Duration(days: 2));

    final got = await repo.bestEffortsBefore(Sport.run, at);
    final s1 = (await repo.stats(slow.id))!.bestEfforts;
    final s2 = (await repo.stats(fast.id))!.bestEfforts;
    expect(got.keys, unorderedEquals({...s1.keys, ...s2.keys}));
    for (final target in got.keys) {
      expect(got[target], [?s1[target], ?s2[target]].reduce((a, b) => a < b ? a : b));
    }
    expect(await repo.bestEffortsBefore(Sport.run, d0), isEmpty);
  });

  test('statistiques d\'une autre forme : relues en entier', () async {
    final saved = await repo.save(run(DateTime.utc(2026, 11, 2, 7), 3));
    final stats = (await repo.stats(saved.id))!;
    // `bestEfforts` écrit en dernier : le découpage par sous-chaîne échoue, la ligne est relue
    // en entier.
    final json = stats.toJson();
    final best = json.remove('bestEfforts');
    json['bestEfforts'] = best;
    await store.db.update(
      'activities',
      {'stats': jsonEncode(json)},
      where: 'id = ?',
      whereArgs: [saved.id],
    );
    final got = await repo.bestEffortsBefore(Sport.run, DateTime.utc(2027));
    expect(got, stats.bestEfforts);
  });

  test('records battus : plus rapide strictement, ou première fois', () {
    expect(brokenRecords({400: 100, 1000: 300, 5000: 1500}, {400: 90, 1000: 300}), {5000: null});
    expect(brokenRecords({400: 80, 1000: 290}, {400: 90, 1000: 300}), {400: 90.0, 1000: 300.0});
    expect(brokenRecords({}, {400: 90}), isEmpty);
  });
}
