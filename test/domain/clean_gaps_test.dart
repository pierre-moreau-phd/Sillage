// Nettoyage qui se recale (S5, relecture S4 3.1) : sport inconnu, premier point aberrant, trous
// en voiture entre deux parties, pause FIT. Le tracé garde ses points ; le trou compte comme une
// pause (ni distance ni temps inventés). Le direct (`LiveTracker`) suit les mêmes règles.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/domain/src/track_filter.dart';

import '../../tool/parcours/fit_writer.dart' as writer;
import 'helpers.dart';

/// Point à [east] m à l'est et [north] m au nord de l'origine, [s] secondes après t0.
TrackPoint _pt(double s, double east, [double north = 0]) => TrackPoint(
  time: t0.add(Duration(microseconds: (s * 1e6).round())),
  lat: lat0 + northDegrees(north),
  lon: lon0 + eastDegrees(east),
);

/// GPX d'un seul `trk` ; un `trkseg` par liste de [segments] ; `type` facultatif.
String _gpx(List<List<TrackPoint>> segments, {String? type}) {
  final b = StringBuffer('<?xml version="1.0"?><gpx version="1.1"><trk>');
  if (type != null) b.write('<type>$type</type>');
  for (final seg in segments) {
    b.write('<trkseg>');
    for (final p in seg) {
      b.write(
        '<trkpt lat="${p.lat}" lon="${p.lon}"><time>${p.time.toIso8601String()}</time></trkpt>',
      );
    }
    b.write('</trkseg>');
  }
  return (b..write('</trk></gpx>')).toString();
}

/// FIT de [points] avec un arrêt du chrono de [stop] à [start] (secondes depuis t0).
Uint8List _fitWithPause(List<TrackPoint> points, int stop, int start, {int sport = 17}) {
  final w = writer.FitWriter();
  final ts = writer.fitSeconds(t0);
  w.define(0, 20, const [
    (253, 4, writer.FitBase.uint32),
    (0, 4, writer.FitBase.sint32),
    (1, 4, writer.FitBase.sint32),
  ]);
  w.define(1, 21, const [
    (253, 4, writer.FitBase.uint32),
    (0, 1, writer.FitBase.enum_),
    (1, 1, writer.FitBase.enum_),
  ]);
  w.write(1, [ts, 0, 0]);
  for (final p in points) {
    final s = p.time.difference(t0).inSeconds;
    if (s == start) w.write(1, [ts + start, 0, 0]);
    w.write(0, [ts + s, writer.semicircles(p.lat), writer.semicircles(p.lon)]);
    if (s == stop) w.write(1, [ts + stop, 0, 4]);
  }
  w
    ..define(2, 18, const [(5, 1, writer.FitBase.enum_)])
    ..write(2, [sport]);
  return w.finish();
}

/// Rejoue [raw] dans un suivi en direct.
LiveTracker _live(List<TrackPoint> raw, Sport sport) {
  final live = LiveTracker(sport);
  raw.forEach(live.add);
  return live;
}

void main() {
  test('vélo sans type à 8 m/s : sport autre, aucun point perdu', () {
    final ride = [for (var t = 0; t <= 1800; t++) _pt(t.toDouble(), 8.0 * t)];
    final a = parseGpx(_gpx([ride]));
    expect(a.sport, Sport.other);
    expect(a.points, hasLength(1801));
    expect(computeStats(a).distance, closeTo(14400, 1));
  });

  test('premier point en (0, 0) : écarté, la course entière reste', () {
    final run = [for (var t = 1; t <= 3600; t++) _pt(t.toDouble(), 3.0 * t)];
    final zero = TrackPoint(time: t0, lat: 0, lon: 0);
    final a = parseGpx(
      _gpx([
        [zero, ...run],
      ], type: 'running'),
    );
    expect(a.points, hasLength(3600));
    expect(a.start, run.first.time);
    expect(a.pauses, isEmpty);
    expect(computeStats(a).distance, closeTo(3 * 3599, 1));
  });

  test('premier point décalé de 400 m (GPS à froid) : écarté sans faire tomber la suite', () {
    final run = [for (var t = 1; t <= 600; t++) _pt(t.toDouble(), 3.0 * t)];
    final out = cleanTrack([_pt(0, 0, 400), ...run], Sport.run);
    expect(out, run);
  });

  test('deux trkseg séparés par 30 km de voiture : les deux parties gardées, trou = pause', () {
    final first = [for (var t = 0; t <= 3600; t++) _pt(t.toDouble(), 1.2 * t)];
    final second = [for (var t = 0; t <= 3600; t++) _pt(5400.0 + t, 4320 + 30000 + 1.2 * t)];
    final a = parseGpx(_gpx([first, second], type: 'hiking'));
    expect(a.points, hasLength(7202));
    expect(a.pauses, [TimeRange(first.last.time, second.first.time)]);
    final s = computeStats(a);
    expect(s.distance, closeTo(2 * 4320, 1)); // la voiture ne compte pas
    expect(s.moving, closeTo(7200, 1)); // ni les 30 min du trajet
    expect(s.elapsed, 9000);
  });

  test('pause du chrono FIT avec 6 km de voiture : toute la reprise gardée', () {
    final pts = [
      for (var t = 0; t <= 600; t++) _pt(t.toDouble(), 1.2 * t),
      for (var t = 0; t <= 1800; t++) _pt(1200.0 + t, 720 + 6000 + 1.2 * t),
    ];
    final a = parseFit(_fitWithPause(pts, 600, 1200));
    expect(a.sport, Sport.hike);
    expect(a.pauses, hasLength(1));
    expect(a.points, hasLength(pts.length));
    final s = computeStats(a);
    expect(s.distance, closeTo(720 + 2160, 1));
    expect(s.moving, closeTo(600 + 1800, 1));
  });

  test('téléportation sans silence : 5 points cohérents recalent, le saut devient une pause', () {
    final raw = [
      for (var t = 0; t <= 100; t++) _pt(t.toDouble(), 3.0 * t),
      for (var t = 101; t <= 200; t++) _pt(t.toDouble(), 5000 + 3.0 * t),
    ];
    final c = cleanWithGaps(raw, Sport.run);
    expect(c.points, raw);
    expect(c.pauses, [TimeRange(raw[100].time, raw[101].time)]);
  });

  test('point aberrant isolé au milieu : retiré, pas de pause', () {
    final raw = [for (var t = 0; t <= 100; t++) _pt(t.toDouble(), 3.0 * t)];
    final spiked = [...raw.sublist(0, 50), _pt(49.5, 3000), ...raw.sublist(50)];
    final c = cleanWithGaps(spiked, Sport.run);
    expect(c.points, raw);
    expect(c.pauses, isEmpty);
  });

  test('saut impossible après plus de 60 s de silence : repart aussitôt', () {
    final raw = [
      for (var t = 0; t <= 10; t++) _pt(t.toDouble(), 3.0 * t),
      for (var t = 80; t <= 82; t++) _pt(t.toDouble(), 2000 + 3.0 * t),
    ];
    final c = cleanWithGaps(raw, Sport.run);
    expect(c.points, raw);
    expect(c.pauses, [TimeRange(raw[10].time, raw[11].time)]);
  });

  test('tous les points à la même heure : refusé (pas de tracé), pas « 0 km »', () {
    final same = [for (var i = 0; i < 5; i++) _pt(0, 3.0 * i)];
    expect(() => parseGpx(_gpx([same], type: 'running')), throwsFormatException);
  });

  test('marche choisie par erreur pour du vélo : limite connue, le sport reste à corriger', () {
    // Points espacés de 8 m chaque seconde : jamais plausibles à 5 m/s, même entre eux.
    final ride = [for (var t = 0; t <= 60; t++) _pt(t.toDouble(), 8.0 * t)];
    expect(cleanTrack(ride, Sport.walk), hasLength(1));
  });

  group('le direct suit les mêmes règles', () {
    final cases = <String, (List<TrackPoint>, Sport)>{
      '(0, 0) en tête': (
        [
          TrackPoint(time: t0, lat: 0, lon: 0),
          for (var t = 1; t <= 300; t++) _pt(t * 1.0, 3.0 * t),
        ],
        Sport.run,
      ),
      'premier point décalé': (
        [_pt(0, 0, 400), for (var t = 1; t <= 300; t++) _pt(t * 1.0, 3.0 * t)],
        Sport.run,
      ),
      'téléportation': (
        [
          for (var t = 0; t <= 100; t++) _pt(t.toDouble(), 3.0 * t),
          for (var t = 101; t <= 200; t++) _pt(t.toDouble(), 5000 + 3.0 * t),
        ],
        Sport.run,
      ),
      'silence puis saut': (
        [
          for (var t = 0; t <= 100; t++) _pt(t.toDouble(), 1.0 * t),
          for (var t = 400; t <= 500; t++) _pt(t.toDouble(), 9000 + 1.0 * t),
        ],
        Sport.walk,
      ),
    };
    cases.forEach((name, c) {
      test(name, () {
        final (raw, sport) = c;
        final batch = cleanWithGaps(raw, sport);
        final live = _live(raw, sport);
        expect(live.points, batch.points);
        expect(live.pauses, batch.pauses);
        final stats = computeStats(activityOf(live.points, sport: sport, pauses: live.pauses));
        expect(live.snapshot.distance, closeTo(stats.distance, 1e-6));
        expect(live.snapshot.moving, closeTo(stats.moving, 1e-6));
      });
    });
  });
}
