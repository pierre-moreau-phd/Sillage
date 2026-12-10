import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

const _gpxHead =
    '<?xml version="1.0"?><gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1">';

/// GPX d'un vélo à 10 m/s vers l'est, sans `type`.
String _fastRideWithoutType() {
  final pts = eastTrack(120, (_) => 10);
  final b = StringBuffer('$_gpxHead<trk><name>Vélo</name><trkseg>');
  for (final p in pts) {
    b.write(
      '<trkpt lat="${p.lat}" lon="${p.lon}"><time>${p.time.toIso8601String()}</time></trkpt>',
    );
  }
  return '$b</trkseg></trk></gpx>';
}

void main() {
  group('parseGpx', () {
    test('fixture : nom, sport, départ, points, source', () {
      final a = gpxFixture('course_portion_a.gpx');
      expect(a.name, 'Course A — portion commune');
      expect(a.sport, Sport.run);
      expect(a.start, DateTime.utc(2026, 11, 7, 8));
      expect(a.points, hasLength(710));
      expect(a.points.first.lat, 48.8317573);
      expect(a.points.first.ele, 49.9);
      expect(a.source, ActivitySource.gpx);
      expect(a.pauses, isEmpty);
      expect(a.id, matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(gpxFixture('velo_aller_retour_20km.gpx').sport, Sport.ride);
    });

    test('GPX 1.0, préfixes, fuseau, entités, cardio Garmin', () {
      const xml =
          '<?xml version="1.0" encoding="UTF-8"?>\n<!-- export -->\n'
          '<gpx:gpx version="1.0" xmlns:gpx="http://www.topografix.com/GPX/1/0" '
          'xmlns:tp="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">'
          '<gpx:trk><gpx:name>Rando &amp; pique-nique</gpx:name><gpx:type>Hike</gpx:type>'
          '<gpx:trkseg>'
          '<gpx:trkpt lat="45.0" lon="6.0"><gpx:ele>1200.5</gpx:ele>'
          '<gpx:time>2026-07-14T10:00:00+02:00</gpx:time><gpx:extensions><tp:TrackPointExtension>'
          '<tp:hr>121</tp:hr></tp:TrackPointExtension></gpx:extensions></gpx:trkpt>'
          '<gpx:trkpt lat="45.0001" lon="6.0"><gpx:time>2026-07-14T08:00:05.250Z</gpx:time>'
          '</gpx:trkpt><gpx:trkpt lat="45.0002" lon="6.0"></gpx:trkpt>'
          '</gpx:trkseg></gpx:trk></gpx:gpx>';
      final a = parseGpx(xml);
      expect(a.name, 'Rando & pique-nique');
      expect(a.sport, Sport.hike);
      expect(a.points, hasLength(2)); // le point sans heure est ignoré
      expect(a.start, DateTime.utc(2026, 7, 14, 8));
      expect(a.points.first.hr, 121);
      expect(a.points.first.ele, 1200.5);
      expect(a.points[1].time, DateTime.utc(2026, 7, 14, 8, 0, 5, 250));
    });

    test('type inconnu ou absent : autre (jamais marche) ; types numériques de Strava', () {
      String withType(String type) =>
          '$_gpxHead<trk>$type<trkseg><trkpt lat="1" lon="1"><time>2026-01-01T00:00:00Z</time>'
          '</trkpt><trkpt lat="1" lon="1.00001"><time>2026-01-01T00:00:01Z</time>'
          '</trkpt></trkseg></trk></gpx>';
      expect(parseGpx(withType('')).sport, Sport.other);
      expect(parseGpx(withType('<type>yoga</type>')).sport, Sport.other);
      expect(parseGpx(withType('<type>other</type>')).sport, Sport.other);
      expect(parseGpx(withType('<type>9</type>')).sport, Sport.run);
      expect(parseGpx(withType('<type>1</type>')).sport, Sport.ride);
      expect(parseGpx(withType('<type>mountain_biking</type>')).sport, Sport.ride);
    });

    test('sport imposé : un vélo à 10 m/s sans type ne perd aucun point', () {
      final xml = _fastRideWithoutType();
      final asRide = parseGpx(xml, sport: Sport.ride);
      expect(asRide.sport, Sport.ride);
      expect(asRide.points, hasLength(121));
      // Sans type (S5) : « autre », plafond large, aucun point perdu non plus.
      final unknown = parseGpx(xml);
      expect(unknown.sport, Sport.other);
      expect(unknown.points, hasLength(121));
    });

    test('nom des métadonnées en secours, octets NUL de fin tolérés (relecture S4 3.9)', () {
      final ride = _fastRideWithoutType();
      final noTrkName = ride
          .replaceFirst('<trk><name>Vélo</name>', '<trk>')
          .replaceFirst(_gpxHead, '$_gpxHead<metadata><name>Matinale</name></metadata>');
      expect(parseGpx(noTrkName).name, 'Matinale');
      expect(parseGpx(ride).name, 'Vélo');
      expect(parseGpx('$ride\u0000\u0000\u0000').points, isNotEmpty);
    });

    test('erreurs claires', () {
      expect(() => parseGpx('<html></html>'), throwsA(_refused(FileError.wrongFormat, 'html')));
      expect(() => parseGpx('$_gpxHead<trk></trk></gpx>'), throwsA(_refused(FileError.noPoints)));
      expect(
        () => parseGpx('$_gpxHead<trk><trkseg>'),
        throwsA(_refused(FileError.corrupt, 'tronqué')),
      );
      expect(() => parseGpx(''), throwsA(_refused(FileError.corrupt)));
      expect(() => parseGpx('<gpx a=1></gpx>'), throwsA(_refused(FileError.corrupt)));
    });
  });

  group('toGpx', () {
    test('aller-retour : mêmes points, nom et sport', () {
      final a = gpxFixture('course_boucle_5km.gpx');
      final back = parseGpx(toGpx(a));
      expect(back.points, a.points);
      expect(back.name, a.name);
      expect(back.sport, a.sport);
    });

    test('aller-retour au millimètre et à la seconde : cardio, sans altitude, ms, caractères', () {
      final pts = [
        TrackPoint(time: t0, lat: 51.4778, lon: -0.0000005, ele: -3.25, hr: 150),
        TrackPoint(time: t0.add(const Duration(milliseconds: 1500)), lat: 51.47781, lon: 0.0001),
        TrackPoint(time: t0.add(const Duration(seconds: 3)), lat: 51.47782, lon: 0.0002, hr: 151),
      ];
      final a = Activity(
        id: 'a',
        sport: Sport.walk,
        name: 'Greenwich <"méridien"> & thé',
        start: t0,
        points: pts,
        source: ActivitySource.record,
      );
      final back = parseGpx(toGpx(a));
      expect(back.name, a.name);
      expect(back.sport, Sport.walk);
      expect(back.points, hasLength(3));
      for (var i = 0; i < 3; i++) {
        final p = back.points[i], q = pts[i];
        expect(distanceMeters(p.lat, p.lon, q.lat, q.lon), lessThan(0.001));
        expect(p.time, q.time);
        expect(p.ele, q.ele);
        expect(p.hr, q.hr);
      }
      expect(toGpx(a), isNot(contains('e-7')));
    });

    test('un trkseg par partie entre pauses ; tous les sports relus', () {
      final pts = eastTrack(20, (_) => 3);
      final pause = TimeRange(pts[9].time, pts[10].time);
      for (final sport in Sport.values) {
        final a = activityOf(pts, sport: sport, pauses: [pause]);
        final xml = toGpx(a);
        expect('<trkseg>'.allMatches(xml), hasLength(2));
        expect(parseGpx(xml).sport, sport);
      }
    });
  });
}

/// Refus du lecteur : code [error], détail technique contenant [text].
Matcher _refused(FileError error, [String text = '']) => isA<FileFormatException>()
    .having((e) => e.error, 'error', error)
    .having((e) => e.message, 'message', contains(text));
