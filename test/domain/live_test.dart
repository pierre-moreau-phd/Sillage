import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

LiveTracker _feed(Sport sport, Iterable<TrackPoint> points, {bool autoPause = true}) {
  final live = LiveTracker(sport, autoPause: autoPause);
  for (final p in points) {
    live.add(p);
  }
  return live;
}

void main() {
  const files = [
    'course_boucle_5km.gpx',
    'velo_aller_retour_20km.gpx',
    'course_portion_a.gpx',
    'course_portion_b.gpx',
    'course_portion_c.gpx',
    'emulateur_1km.gpx',
  ];
  for (final file in files) {
    test('$file : le direct concorde avec computeStats', () {
      final a = gpxFixture(file);
      final live = _feed(a.sport, a.points);
      final snap = live.snapshot;
      final batch = computeStats(a);
      expect(live.points, a.points);
      expect((snap.distance - batch.distance).abs() / batch.distance, lessThan(0.005));
      expect(snap.distance, closeTo(batch.distance, 1e-6));
      expect(snap.moving, closeTo(batch.moving, 1e-6));
      expect(snap.elevationGain, closeTo(batch.elevationGain!, 1e-9));
      expect(snap.elapsed, batch.elapsed);
      expect(snap.pointCount, a.points.length);
      expect(snap.lastPoint, a.points.last);
    });
  }

  test('avant le premier point : état vide', () {
    final live = LiveTracker(Sport.run);
    expect(live.snapshot, LiveSnapshot.empty);
    expect(live.points, isEmpty);
    expect(LiveSnapshot.empty.pace, isNull);
  });

  test('filtre comme cleanTrack : précision, saut, doublon', () {
    final good = eastTrack(10, (_) => 3);
    final live = LiveTracker(Sport.run)
      ..add(good[0])
      ..add(TrackPoint(time: good[1].time, lat: good[1].lat, lon: good[1].lon, accuracy: 40))
      ..add(good[1])
      ..add(good[1]) // doublon
      ..add(TrackPoint(time: good[2].time, lat: good[2].lat + northDegrees(200), lon: good[2].lon))
      ..add(good[2]);
    expect(live.points, good.sublist(0, 3));
  });

  test('vitesse lissée, allure, pause automatique en direct', () {
    final moving = _feed(Sport.run, eastTrack(60, (_) => 4)).snapshot;
    expect(moving.speed, closeTo(4, 1e-6));
    expect(moving.pace, closeTo(250, 1e-3));
    expect(moving.autoPaused, isFalse);
    final stopped = _feed(Sport.run, eastTrack(80, (t) => t > 60 ? 0 : 4)).snapshot;
    expect(stopped.autoPaused, isTrue);
    expect(stopped.speed, 0);
    expect(stopped.pace, isNull);
    expect(stopped.moving, closeTo(60, 1));
    expect(stopped.elapsed, 80);
  });

  test('pause manuelle : points ignorés, écart non compté, pause rendue', () {
    final before = eastTrack(100, (_) => 3);
    final during = eastTrack(50, (_) => 3, start: t0.add(const Duration(seconds: 120)));
    final after = eastTrack(
      100,
      (_) => 3,
      start: t0.add(const Duration(seconds: 300)),
    ).map((p) => TrackPoint(time: p.time, lat: p.lat + northDegrees(2000), lon: p.lon)).toList();
    final live = _feed(Sport.run, before)..pause(t0.add(const Duration(seconds: 100)));
    for (final p in during) {
      live.add(p);
    }
    expect(live.snapshot.speed, 0);
    expect(live.pauses, isEmpty); // pause en cours : pas encore rendue
    live.resume(t0.add(const Duration(seconds: 300)));
    for (final p in after) {
      live.add(p);
    }
    final snap = live.snapshot;
    expect(live.pauses, [
      TimeRange(t0.add(const Duration(seconds: 100)), t0.add(const Duration(seconds: 300))),
    ]);
    // Le premier point après la reprise est gardé malgré les 2 km de « saut ».
    expect(live.points, hasLength(before.length + after.length));
    expect(snap.distance, closeTo(600, 0.2)); // seconde moitié 2 km plus au nord
    expect(snap.moving, closeTo(200, 1e-9));
    expect(snap.elapsed, 400);
    final batch = computeStats(activityOf(live.points, pauses: live.pauses));
    expect(batch.distance, closeTo(snap.distance, 1e-6));
    expect(batch.moving, closeTo(snap.moving, 1e-6));
  });

  test('pause et reprise sans effet hors de propos ; pause nulle ignorée', () {
    final pts = eastTrack(20, (_) => 3);
    final live = _feed(Sport.run, pts.take(10))
      ..resume(t0) // pas de pause en cours
      ..pause(t0.add(const Duration(seconds: 9)))
      ..pause(t0.add(const Duration(seconds: 15))) // déjà en pause
      ..resume(t0.add(const Duration(seconds: 9))); // durée nulle
    expect(live.pauses, isEmpty);
    for (final p in pts.skip(10)) {
      live.add(p);
    }
    expect(live.snapshot.distance, closeTo(60, 0.01));
  });

  test('pause manuelle dans une vraie sortie : comme computeStats sur les mêmes données', () {
    // Relecture S4 7.2 : comparé au calcul d'origine, pas à un second rejeu identique.
    final a = gpxFixture('course_boucle_5km.gpx');
    final live = LiveTracker(Sport.run);
    for (var i = 0; i < a.points.length; i++) {
      if (i == 700) live.pause(a.points[i].time);
      if (i == 760) live.resume(a.points[i].time);
      live.add(a.points[i]);
    }
    // Les points reçus pendant la pause sont ignorés ; la pause va du 700e au 760e point.
    final kept = [...a.points.take(700), ...a.points.skip(760)];
    final pause = TimeRange(a.points[700].time, a.points[760].time);
    expect(live.points, kept);
    expect(live.pauses, [pause]);
    final snap = live.snapshot;
    final batch = computeStats(activityOf(kept, pauses: [pause]));
    expect(snap.distance, closeTo(batch.distance, 1e-6));
    expect(snap.moving, closeTo(batch.moving, 1e-6));
    expect(snap.elevationGain, closeTo(batch.elevationGain!, 1e-9));
    expect(snap.elapsed, batch.elapsed);
    // Rien n'est compté du 699e au 760e point : la sortie entière a exactement ce chemin de plus.
    var gap = 0.0;
    for (var i = 700; i <= 760; i++) {
      final p = a.points[i - 1], q = a.points[i];
      gap += distanceMeters(p.lat, p.lon, q.lat, q.lon);
    }
    expect(computeStats(a).distance - snap.distance, closeTo(gap, 1e-6));
    expect(snap.elapsed, a.points.last.time.difference(a.points.first.time).inSeconds);
  });
}
