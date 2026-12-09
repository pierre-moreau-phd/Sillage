import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/effort_history.dart';
import 'package:sillage/data/heat_data.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/data/track_codec.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_files.dart';

// Records (`personalBests`) et chaleur lus sur une vraie base, avec le vrai domaine
// (statistiques complètes : le découpage SQL de `bestEfforts` est vérifié sur le JSON réel).

void main() {
  late SillageStore store;
  late ActivityRepository activities;
  late HeatData heat;

  setUp(() async {
    store = await openTestStore();
    activities = ActivityRepository(
      store,
      SettingsRepository(SqlKeyValueStore(store)),
      worker: runInline,
    );
    heat = HeatData(store, worker: runInline);
  });
  tearDown(() => closeTestStore(store));

  test(
    'records : ceux du domaine sur toutes les activités, d’après les statistiques rangées',
    () async {
      final slow = sampleActivity(start: DateTime.utc(2026, 11, 1), n: 700, name: 'Lente');
      final fast = sampleActivity(start: DateTime.utc(2026, 11, 8), n: 400, name: 'Courte');
      final ride = sampleActivity(sport: Sport.ride, start: DateTime.utc(2026, 11, 9), n: 300);
      for (final a in [slow, fast, ride]) {
        await activities.save(a);
      }
      final expected = personalRecords([
        for (final a in [slow, fast, ride])
          ((await activities.load(a.id))!, (await activities.stats(a.id))!),
      ]);

      final records = await activities.personalBests();
      expect(records, expected);
      // 700 points à 1 Hz, environ 2,9 m/s : 400 m, 1 km et 1 mile ; le vélo n'atteint pas 5 km.
      expect(records.map((r) => r.target), [400, 1000, 1609]);
      expect(records.every((r) => r.sport == Sport.run), isTrue);
    },
  );

  test('records : aucune activité, aucun record', () async {
    expect(await activities.personalBests(), isEmpty);
  });

  test('chaleur : une grille par sport, celle du domaine sur les tracés rangés', () async {
    final a = sampleActivity(start: DateTime.utc(2026, 11, 1), n: 300);
    final b = sampleActivity(start: DateTime.utc(2026, 11, 2), n: 300);
    final c = sampleActivity(sport: Sport.ride, start: DateTime.utc(2026, 11, 3), n: 300);
    for (final x in [a, b, c]) {
      await activities.save(x);
    }
    List<(double, double)> path(Activity x) => [for (final p in x.points) (p.lat, p.lon)];
    final stored = [
      for (final x in [a, b, c]) (await activities.load(x.id))!,
    ];

    final grids = await heat.grids();
    expect(grids.keys, {Sport.run, Sport.ride});
    expect(grids[Sport.run], buildHeat([path(stored[0]), path(stored[1])], zoom: heatZoom));
    expect(grids[Sport.ride], buildHeat([path(stored[2])], zoom: heatZoom));
    expect(grids[Sport.run]!.max, 2);
  });

  test('chaleur : un tracé manquant est ignoré', () async {
    final a = sampleActivity(start: DateTime.utc(2026, 11, 1));
    await activities.save(a);
    await store.tracks.delete(a.id);
    expect((await heat.grids())[Sport.run]!.counts, isEmpty);
  });

  test('decodeTrackPath : les positions de decodeTrack, sans le reste', () {
    final points = sampleActivity().points;
    final bytes = encodeTrack(points);
    expect(decodeTrackPath(bytes), [for (final p in decodeTrack(bytes)) (p.lat, p.lon)]);
    expect(() => decodeTrackPath(bytes.sublist(0, bytes.length - 1)), throwsFormatException);
  });
}
