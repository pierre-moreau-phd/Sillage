import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/segment_repository.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_domain.dart';
import '../support/fake_files.dart';

void main() {
  late SillageStore store;
  late ActivityRepository activities;
  late SegmentRepository segments;

  setUp(() async {
    store = await openTestStore();
    final settings = SettingsRepository(SqlKeyValueStore(store));
    activities = ActivityRepository(store, settings, stats: fakeStats, efforts: fakeEfforts);
    segments = SegmentRepository(store, fromActivity: fakeSegment, efforts: fakeEfforts);
  });
  tearDown(() => closeTestStore(store));

  test('create cherche les passages dans les activités du même sport seulement', () async {
    final slow = sampleActivity(n: 200, start: DateTime.utc(2026, 1, 1), name: 'Lente');
    final fast = sampleActivity(n: 100, start: DateTime.utc(2026, 2, 1), name: 'Rapide');
    final ride = sampleActivity(sport: Sport.ride, start: DateTime.utc(2026, 3, 1));
    for (final a in [slow, fast, ride]) {
      await activities.save(a);
    }
    final segment = await segments.create(fast, 0, 20, 'Ligne droite');
    expect(segment.sport, Sport.run);
    expect((await segments.list()).single.name, 'Ligne droite');
    expect(await segments.get(segment.id), segment);

    // Classement : du plus rapide au plus lent (la doublure prend tout le tracé).
    final efforts = await segments.efforts(segment.id);
    expect([for (final e in efforts) e.activityId], [fast.id, slow.id]);
    expect(efforts.first.seconds, lessThan(efforts.last.seconds));
  });

  test('une activité enregistrée après la création du segment y est rangée', () async {
    final first = sampleActivity(start: DateTime.utc(2026, 1, 1));
    await activities.save(first);
    final segment = await segments.create(first, 0, 20, 'Départ');
    final later = sampleActivity(n: 60, start: DateTime.utc(2026, 4, 1));
    await activities.save(later);
    expect(await segments.efforts(segment.id), hasLength(2));
  });

  test('rename, delete (passages supprimés) et tracé illisible ignoré', () async {
    final a = sampleActivity();
    final b = sampleActivity(start: DateTime.utc(2026, 5, 1));
    await activities.save(a);
    await activities.save(b);
    await store.tracks.file(b.id).writeAsString('abîmé');
    final segment = await segments.create(a, 0, 20, 'Départ');
    expect(await segments.efforts(segment.id), hasLength(1));
    await segments.rename(segment.id, 'Autre nom');
    expect((await segments.get(segment.id))!.name, 'Autre nom');
    await segments.delete(segment.id);
    expect(await segments.list(), isEmpty);
    expect(await store.db.query('segment_efforts'), isEmpty);
  });
}
