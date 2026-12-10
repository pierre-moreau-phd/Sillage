import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

/// Indices de A les plus proches de l'entrée (269,82 s) et de la sortie (485,82 s) de la
/// portion commune (README des fixtures) : un point par seconde depuis le départ.
const _entryA = 270, _exitA = 486;

/// Activité qui parcourt les points de [source] à l'envers, au même rythme.
Activity _reversed(Activity source) {
  final pts = source.points.reversed.toList();
  return activityOf([
    for (var i = 0; i < pts.length; i++)
      TrackPoint(
        time: t0.add(Duration(seconds: i)),
        lat: pts[i].lat,
        lon: pts[i].lon,
      ),
  ]);
}

void main() {
  final a = gpxFixture('course_portion_a.gpx');
  final segment = segmentFromActivity(a, _entryA, _exitA, 'Portion commune');

  group('segmentFromActivity', () {
    test('tracé, longueur, sport, identifiant', () {
      expect(segment.path, hasLength(_exitA - _entryA + 1));
      expect(segment.path.first, (a.points[_entryA].lat, a.points[_entryA].lon));
      expect(segment.sport, Sport.run);
      expect(segment.name, 'Portion commune');
      expect(segment.id, matches(RegExp(r'^[0-9a-f]{16}$')));
      // 800 m théoriques ; le bruit GPS de A allonge un peu le tracé.
      expect(segment.length, inInclusiveRange(800, 812));
    });

    test('RangeError si indices hors limites ou dans le désordre', () {
      expect(() => segmentFromActivity(a, -1, 10, 'x'), throwsRangeError);
      expect(() => segmentFromActivity(a, 0, a.points.length, 'x'), throwsRangeError);
      expect(() => segmentFromActivity(a, 10, 10, 'x'), throwsRangeError);
      expect(() => segmentFromActivity(a, 20, 10, 'x'), throwsRangeError);
    });

    test('RangeError sous 10 m (deux points pris à l\'arrêt)', () {
      final still = activityOf([
        TrackPoint(time: t0, lat: lat0, lon: lon0),
        TrackPoint(time: t0.add(const Duration(seconds: 5)), lat: lat0, lon: lon0 + eastDegrees(2)),
      ]);
      expect(() => segmentFromActivity(still, 0, 1, 'x'), throwsRangeError);
    });
  });

  group('findEfforts sur la portion commune', () {
    for (final (file, theory) in [
      ('course_portion_a.gpx', 216.0),
      ('course_portion_b.gpx', 252.0),
      ('course_portion_c.gpx', 288.0),
    ]) {
      test('$file : passage retrouvé, temps à 1 s près de $theory s', () {
        final act = gpxFixture(file);
        final efforts = findEfforts(segment, act);
        expect(efforts, hasLength(1));
        final e = efforts.single;
        expect(e.seconds, closeTo(theory, 1));
        expect(e.segmentId, segment.id);
        expect(e.activityId, act.id);
        expect(e.startIndex, lessThan(e.endIndex));
        expect(e.start.isAfter(act.start), isTrue);
      });
    }

    test('A sur son propre segment : temps exact', () {
      final e = findEfforts(segment, a).single;
      expect((e.startIndex, e.endIndex), (_entryA, _exitA));
      expect(e.seconds, closeTo(216, 1e-6));
      expect(e.start, a.points[_entryA].time);
    });

    test('course B lue en FIT : même passage', () {
      final fit = parseFit(fixtureBytes('course_portion_b.fit'));
      expect(findEfforts(segment, fit).single.seconds, closeTo(252, 1));
    });

    test('pas à l\'envers, pas sur la boucle de 5 km, pas sur le vélo', () {
      expect(findEfforts(segment, _reversed(a)), isEmpty);
      expect(findEfforts(segment, gpxFixture('course_boucle_5km.gpx')), isEmpty);
      final ride = gpxFixture('velo_aller_retour_20km.gpx');
      expect(findEfforts(segment, ride.copyWith(sport: Sport.run)), isEmpty);
    });

    test('autre sport : aucun passage', () {
      expect(findEfforts(segment, a.copyWith(sport: Sport.ride)), isEmpty);
    });

    test('deux passages dans une même activité', () {
      final b = gpxFixture('course_portion_b.gpx');
      final later = [
        for (final p in b.points)
          TrackPoint(time: p.time.add(const Duration(hours: 1)), lat: p.lat, lon: p.lon),
      ];
      final efforts = findEfforts(segment, activityOf([...b.points, ...later]));
      expect(efforts, hasLength(2));
      expect(efforts[1].start.difference(efforts[0].start).inSeconds, closeTo(3600, 1));
      expect(efforts[1].seconds, closeTo(efforts[0].seconds, 1e-6));
    });

    test('détour : moins de 90 % du segment à moins de 30 m, pas de passage', () {
      final b = gpxFixture('course_portion_b.gpx');
      final e = findEfforts(segment, b).single;
      final mid = (e.startIndex + e.endIndex) ~/ 2;
      // Environ 160 m du milieu de la portion (20 %) déportés de 80 m vers le nord.
      final detour = [
        for (var i = 0; i < b.points.length; i++)
          (i - mid).abs() > 25
              ? b.points[i]
              : TrackPoint(
                  time: b.points[i].time,
                  lat: b.points[i].lat + northDegrees(80),
                  lon: b.points[i].lon,
                ),
      ];
      expect(findEfforts(segment, activityOf(detour)), isEmpty);
      // Les mêmes points retirés (le tracé coupe tout droit, à moins de 30 m) : retrouvé.
      final cut = [
        for (var i = 0; i < b.points.length; i++)
          if ((i - mid).abs() > 25) b.points[i],
      ];
      expect(findEfforts(segment, activityOf(cut)), hasLength(1));
    });

    test('activité d\'un seul point : aucun passage', () {
      expect(findEfforts(segment, activityOf([a.points[_entryA]])), isEmpty);
    });
  });
}
