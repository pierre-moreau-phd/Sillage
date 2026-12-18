import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/track_shapes.dart';
import 'package:sillage/ui/services.dart';

import '../ui/activities_support.dart';

void main() {
  late Directory dir;
  late AppServices services;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_shapes_');
    services = await openActivityServices(dir);
  });
  tearDown(() async {
    await services.store.close();
    await dir.delete(recursive: true);
  });

  test('chaque tracé est lu une seule fois ; un tracé illisible est omis', () async {
    var reads = 0;
    final shapes = TrackShapes(
      services.store,
      worker: <T>(FutureOr<T> Function() job) {
        reads++;
        return runInline(job);
      },
    );
    final good = await services.activities.save(fixtureActivity('emulateur_1km.gpx', 'Bonne'));
    final bad = await services.activities.save(fixtureActivity('course_boucle_5km.gpx', 'Abîmée'));
    services.store.tracks.file(bad.id).writeAsBytesSync([1, 2, 3]);

    final found = await shapes.of([good.id, bad.id, '0000000000000000']);
    expect(found.keys, [good.id]);
    expect(found[good.id]!.points.length, greaterThan(10));
    expect(reads, 1);
    expect((await shapes.of([good.id, bad.id])).keys, [good.id]);
    expect(reads, 1);

    shapes.clear(); // sauvegarde restaurée : les tracés ont pu changer
    await shapes.of([good.id]);
    expect(reads, 2);
  });
}
