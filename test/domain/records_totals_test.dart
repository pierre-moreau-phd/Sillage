import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

(Activity, ActivityStats) _entry(String id, Sport sport, DateTime start, Map<int, double> best) {
  final a = Activity(
    id: id,
    sport: sport,
    name: id,
    start: start,
    points: [TrackPoint(time: start, lat: lat0, lon: lon0)],
    source: ActivitySource.record,
  );
  return (
    a,
    ActivityStats(distance: 0, elapsed: 0, moving: 0, avgSpeed: 0, maxSpeed: 0, bestEfforts: best),
  );
}

ActivitySummary _summary(DateTime localStart, double km, {double? gain}) => ActivitySummary(
  id: 'x',
  sport: Sport.run,
  name: '',
  start: localStart.toUtc(),
  distance: km * 1000,
  moving: km * 300,
  elevationGain: gain,
  avgSpeed: 3.33,
);

void main() {
  test('distances cibles par sport', () {
    expect(bestEffortTargets(Sport.run), [400, 1000, 1609, 5000, 10000, 21097, 42195]);
    expect(bestEffortTargets(Sport.walk), bestEffortTargets(Sport.run));
    expect(bestEffortTargets(Sport.ride), [5000, 10000, 20000, 40000, 100000]);
    expect(bestEffortTargets(Sport.hike), [1000, 5000, 10000]);
  });

  group('personalRecords', () {
    final d1 = DateTime.utc(2026, 10, 1), d2 = DateTime.utc(2026, 11, 1);
    test('meilleur temps, tri par sport puis distance', () {
      final records = personalRecords([
        _entry('b', Sport.ride, d1, {5000: 600}),
        _entry('r1', Sport.run, d1, {1000: 260, 5000: 1400}),
        _entry('r2', Sport.run, d2, {1000: 250, 400: 90}),
      ]);
      expect(records.map((r) => (r.sport, r.target, r.seconds, r.activityId)), [
        (Sport.run, 400, 90.0, 'r2'),
        (Sport.run, 1000, 250.0, 'r2'),
        (Sport.run, 5000, 1400.0, 'r1'),
        (Sport.ride, 5000, 600.0, 'b'),
      ]);
      expect(records.first.date, d2);
    });

    test('à égalité, la plus ancienne garde le record', () {
      final records = personalRecords([
        _entry('recent', Sport.run, d2, {1000: 250}),
        _entry('ancienne', Sport.run, d1, {1000: 250}),
      ]);
      expect(records.single.activityId, 'ancienne');
    });

    test('distance hors des cibles du sport ignorée ; liste vide', () {
      expect(
        personalRecords([
          _entry('h', Sport.hike, d1, {400: 100}),
        ]),
        isEmpty,
      );
      expect(personalRecords(const []), isEmpty);
    });

    test('d\'après computeStats sur les fixtures', () {
      final all = [
        for (final f in ['course_portion_a.gpx', 'course_portion_b.gpx', 'course_portion_c.gpx'])
          () {
            final a = gpxFixture(f);
            return (a, computeStats(a));
          }(),
      ];
      final records = personalRecords(all);
      expect(records.map((r) => r.target), [400, 1000, 1609]);
      // A est la plus rapide (4:30/km sur la portion).
      expect(records.every((r) => r.activityId == all.first.$1.id), isTrue);
    });
  });

  group('weeklyTotals (heure locale)', () {
    // Mercredi 9 décembre 2026, 15 h locale : semaine du lundi 7.
    final now = DateTime(2026, 12, 9, 15);

    test('12 semaines, la plus ancienne d\'abord, semaines vides présentes', () {
      final weeks = weeklyTotals(const [], now: now);
      expect(weeks, hasLength(12));
      expect(weeks.last.weekStart, DateTime(2026, 12, 7));
      expect(weeks.first.weekStart, DateTime(2026, 9, 21));
      expect(weeks.every((w) => w.count == 0 && w.distance == 0), isTrue);
      for (var i = 1; i < weeks.length; i++) {
        expect(weeks[i].weekStart.weekday, DateTime.monday);
        expect(weeks[i].weekStart.isAfter(weeks[i - 1].weekStart), isTrue);
      }
    });

    test('bornes : lundi 00:00 et dimanche 23:59 en heure locale', () {
      final weeks = weeklyTotals(
        [
          _summary(DateTime(2026, 12, 7), 5, gain: 20), // lundi 00:00 : semaine en cours
          _summary(DateTime(2026, 12, 6, 23, 59), 10), // dimanche soir : semaine d'avant
          _summary(DateTime(2026, 12, 9, 7), 3, gain: 5),
          _summary(DateTime(2026, 6, 1), 42), // trop ancienne
          _summary(DateTime(2026, 12, 14, 8), 7), // semaine suivante : hors liste
        ],
        now: now,
        weeks: 4,
      );
      expect(weeks, hasLength(4));
      expect(weeks.last.count, 2);
      expect(weeks.last.distance, 8000);
      expect(weeks.last.elevationGain, 25);
      expect(weeks.last.moving, 2400);
      expect(weeks[2].count, 1);
      expect(weeks[2].distance, 10000);
      expect(weeks[2].elevationGain, isNull); // sans altitude : inconnu (relecture S4 4.3)
      expect(weeks[0].count + weeks[1].count, 0);
      expect(weeks.last.elevationPartial, isFalse);
    });

    test('dénivelé partiel : certaines sorties sans altitude (relecture S4 4.3)', () {
      final week = weeklyTotals(
        [_summary(DateTime(2026, 12, 8, 7), 5, gain: 30), _summary(DateTime(2026, 12, 9, 7), 3)],
        now: now,
        weeks: 1,
      ).single;
      expect(week.elevationGain, 30);
      expect(week.elevationPartial, isTrue);
    });

    test('now en UTC : même résultat qu\'en heure locale', () {
      final a = weeklyTotals(const [], now: now, weeks: 3);
      final b = weeklyTotals(const [], now: now.toUtc(), weeks: 3);
      expect(b, a);
    });
  });
}
