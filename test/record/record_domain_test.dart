import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/recorder_service.dart';

import '../support/fake_files.dart';
import '../support/fake_record.dart';

// Enregistrement en direct puis rangement, avec le vrai domaine (suivi, statistiques) et le
// calcul dans un autre isolat : seule la position est simulée.

void main() {
  late SillageStore store;
  late Directory dir;

  setUp(() async {
    store = await openTestStore();
    dir = await Directory.systemTemp.createTemp('sillage_direct_');
  });
  tearDown(() async {
    await closeTestStore(store);
    await dir.delete(recursive: true);
  });

  test('1 km de l’émulateur : direct et rangé donnent les mêmes chiffres', () async {
    final gpx = parseActivityFile(
      'emulateur_1km.gpx',
      File('$fixtures/emulateur_1km.gpx').readAsBytesSync(),
    );
    final location = FakeLocation();
    var now = DateTime.utc(2026, 12, 9, 14);
    final recorder = RecorderService(
      location: location,
      journalFile: File('${dir.path}/recording.journal'),
      autoPause: () async => true,
      clock: () => now,
    );
    await recorder.start(Sport.run);

    // 10 s immobile au départ (pause automatique), puis le parcours au rythme réel.
    final points = [for (var s = 0; s < 10; s++) gpx.points.first, ...gpx.points];
    for (final p in points) {
      now = now.add(const Duration(seconds: 1));
      location.recordingController.add(
        TrackPoint(time: now, lat: p.lat, lon: p.lon, ele: p.ele, accuracy: 5),
      );
      await Future<void>.delayed(Duration.zero);
    }
    final live = recorder.snapshot;
    expect(live.distance, closeTo(1000, 20));
    expect(live.moving, closeTo(330, 1));

    final a = (await recorder.finish())!;
    final activities = ActivityRepository(store, SettingsRepository(SqlKeyValueStore(store)));
    final saved = await activities.save(a);
    expect(saved.distance, live.distance);
    expect(saved.moving, live.moving);
    expect(await store.tracks.read(a.id), hasLength(points.length));
    await location.close();
  });
}
