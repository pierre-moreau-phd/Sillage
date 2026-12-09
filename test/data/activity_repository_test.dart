import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/migrations.dart';
import 'package:sillage/data/rows.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_domain.dart';
import '../support/fake_files.dart';

void main() {
  late SillageStore store;
  late SettingsRepository settings;
  late ActivityRepository repo;

  setUp(() async {
    store = await openTestStore();
    settings = SettingsRepository(SqlKeyValueStore(store));
    // Isolat réel : vérifie aussi que la tâche ne capture rien d'intransmissible.
    repo = ActivityRepository(store, settings, stats: fakeStats, efforts: fakeEfforts);
  });
  tearDown(() => closeTestStore(store));

  test('les migrations créent les quatre tables, version = nombre de migrations', () async {
    final tables = await store.db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
    );
    expect([
      for (final t in tables) t['name'],
    ], containsAll(['activities', 'segment_efforts', 'segments', 'settings']));
    final version = await store.db.rawQuery('PRAGMA user_version');
    expect(version.single.values.single, schemaVersion);
  });

  test('save puis load : même activité (points quantifiés), statistiques rangées', () async {
    final a = sampleActivity();
    final summary = await repo.save(a);
    final back = (await repo.load(a.id))!;
    expect(back.id, a.id);
    expect(back.name, a.name);
    expect(back.sport, a.sport);
    expect(back.start, a.start);
    expect(back.pauses, a.pauses);
    expect(back.source, a.source);
    expect(back.points, hasLength(a.points.length));
    expect(back.points.last.lon, closeTo(a.points.last.lon, 1e-7));
    expect(back.points.first.hr, 140);
    expect(summary.distance, closeTo(fakeLength(a.points), 0.01));
    expect(await repo.stats(a.id), fakeStats(back));
    expect(await store.tracks.file(a.id).exists(), isTrue);
  });

  test('statistiques selon le réglage de pause automatique', () async {
    await settings.setAutoPause(false);
    final a = sampleActivity();
    await repo.save(a);
    final stats = (await repo.stats(a.id))!;
    expect(stats.moving, stats.elapsed + 1); // la doublure signale autoPause = false
  });

  test('list : résumés du plus récent au plus ancien', () async {
    final old = sampleActivity(start: DateTime.utc(2026, 1, 1), name: 'Ancienne');
    final recent = sampleActivity(start: DateTime.utc(2026, 6, 1), name: 'Récente');
    final middle = sampleActivity(start: DateTime.utc(2026, 3, 1), name: 'Milieu');
    for (final a in [old, recent, middle]) {
      await repo.save(a);
    }
    final list = await repo.list();
    expect([for (final s in list) s.name], ['Récente', 'Milieu', 'Ancienne']);
    expect(list.first, ActivitySummary.of(recent, fakeStats((await repo.load(recent.id))!)));
    expect(await repo.count(), 3);
  });

  test('rename, delete et changes', () async {
    final events = <void>[];
    final sub = repo.changes.listen(events.add);
    final a = sampleActivity();
    await repo.save(a);
    await repo.rename(a.id, 'Nouveau nom');
    expect((await repo.list()).single.name, 'Nouveau nom');
    await repo.delete(a.id);
    expect(await repo.list(), isEmpty);
    expect(await repo.load(a.id), isNull);
    expect(await store.tracks.file(a.id).exists(), isFalse);
    await pumpEventQueue();
    expect(events, hasLength(3));
    await sub.cancel();
  });

  test('save range les passages sur les segments existants du même sport', () async {
    final run = sampleActivity();
    final segment = fakeSegment(run, 0, 10, 'Ligne droite');
    final other = fakeSegment(sampleActivity(sport: Sport.ride), 0, 10, 'Vélo');
    await store.db.insert('segments', segmentRow(segment, DateTime.utc(2026)));
    await store.db.insert('segments', segmentRow(other, DateTime.utc(2026)));
    await repo.save(run);
    final efforts = await repo.efforts(run.id);
    expect(efforts, hasLength(1));
    expect(efforts.single.segmentId, segment.id);
    // Réenregistrer remplace les passages au lieu de les doubler.
    await repo.save(run.copyWith(name: 'Bis'));
    expect(await repo.efforts(run.id), hasLength(1));
    await repo.delete(run.id);
    expect(await store.db.query('segment_efforts'), isEmpty);
  });

  test('hasDuplicate : même sport, départ à 60 s près', () async {
    final a = sampleActivity(start: DateTime.utc(2026, 5, 1, 8));
    await repo.save(a);
    expect(await repo.hasDuplicate(Sport.run, DateTime.utc(2026, 5, 1, 8, 0, 59)), isTrue);
    expect(await repo.hasDuplicate(Sport.run, DateTime.utc(2026, 5, 1, 7, 59, 0)), isTrue);
    expect(await repo.hasDuplicate(Sport.run, DateTime.utc(2026, 5, 1, 8, 1, 1)), isFalse);
    expect(await repo.hasDuplicate(Sport.ride, DateTime.utc(2026, 5, 1, 8)), isFalse);
  });

  test('settings : dernier sport et pause automatique (vraie par défaut)', () async {
    expect(await settings.lastSport(), isNull);
    expect(await settings.autoPause(), isTrue);
    await settings.setLastSport(Sport.hike);
    await settings.setAutoPause(false);
    final again = SettingsRepository(SqlKeyValueStore(store));
    expect(await again.lastSport(), Sport.hike);
    expect(await again.autoPause(), isFalse);
  });

  test('une base rouverte garde ses données (pas de nouvelle migration)', () async {
    final a = sampleActivity();
    await repo.save(a);
    await store.replaceFiles(() async {});
    expect((await repo.list()).single.id, a.id);
  });

  test('save ne bloque pas : le calcul se fait dans un autre isolat', () async {
    final heavy = sampleActivity(n: 20000);
    var ticks = 0;
    final timer = Timer.periodic(const Duration(milliseconds: 1), (_) => ticks++);
    await repo.save(heavy);
    timer.cancel();
    expect(ticks, greaterThan(0));
  });
}
