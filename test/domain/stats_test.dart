import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

/// Références de `test/fixtures/README.md` : fichier, distance sans bruit, avec bruit, durée,
/// mouvement théorique (s), D+ sans bruit et avec bruit (hystérésis de 3 m sur les altitudes
/// brutes), puis le D+ de Sillage (moyenne sur 5 points, puis hystérésis de 3 m), au dixième.
const _references = [
  ('course_boucle_5km.gpx', 5000.0, 5025.0, 1537, 1517, 15.1, 15.3, 15.1),
  ('velo_aller_retour_20km.gpx', 19994.2, 20030.2, 2922, 2862, 45.7, 52.1, 49.1),
  ('course_portion_a.gpx', 2621.8, 2635.5, 709, 709, 6.1, 6.1, 6.2),
  ('course_portion_b.gpx', 2940.2, 2958.2, 925, 925, 15.1, 18.2, 18.2),
  ('course_portion_c.gpx', 2585.7, 2603.5, 932, 932, 6.0, 9.0, 9.0),
  ('emulateur_1km.gpx', 1000.0, 1009.7, 330, 330, 3.0, 3.4, 3.1),
];

void main() {
  group('fixtures GPX', () {
    for (final (file, reference, noisy, duration, moving, clean, raw, gain) in _references) {
      test('$file : distance, temps, dénivelé', () {
        final s = computeStats(gpxFixture(file));
        // Haversine sur les points du fichier = la valeur « avec bruit » du README.
        expect(s.distance, closeTo(noisy, 0.06));
        // Et à moins de 1 % de la distance de référence (sans bruit).
        expect((s.distance - reference).abs() / reference, lessThan(0.01));
        expect(s.elapsed, duration);
        expect(s.moving, closeTo(moving.toDouble(), 1));
        // Relecture S4 7.3 : au dixième près (± 3,5 m avant, sur des valeurs de 6 m). Le lissage
        // retire surtout des montées du bruit : entre le D+ sans bruit et le D+ brut avec bruit
        // (au dixième d'arrondi du README près).
        expect(s.elevationGain!, closeTo(gain, 0.06));
        expect(s.elevationGain!, inInclusiveRange(clean - 0.1, raw + 0.1));
        expect(s.elevationLoss, isNotNull);
        expect(s.avgSpeed, closeTo(s.distance / s.moving, 1e-9));
        expect(s.elevationProfile.length, lessThanOrEqualTo(maxProfilePoints));
        expect(s.speedProfile.length, lessThanOrEqualTo(maxProfilePoints));
        final splitMeters = s.splits.fold(0.0, (sum, x) => sum + x.meters);
        expect(splitMeters, closeTo(s.distance, 1));
        expect(s.splits.fold(0.0, (sum, x) => sum + x.seconds), closeTo(s.moving, 1e-6));
      });
    }

    test('sans pause automatique, le mouvement = la durée', () {
      final s = computeStats(gpxFixture('course_boucle_5km.gpx'), autoPause: false);
      expect(s.moving, 1537);
    });
  });

  group('kilomètres', () {
    test('passage interpolé, dernier partiel, dénivelé par kilomètre', () {
      final a = activityOf(eastTrack(625, (_) => 4, ele: (m) => 50 + m / 100));
      final s = computeStats(a);
      expect(s.splits, hasLength(3));
      expect(s.splits[0].seconds, closeTo(250, 0.01));
      expect(s.splits[1].seconds, closeTo(250, 0.01));
      expect(s.splits[2].meters, closeTo(500, 0.01));
      expect(s.splits[2].seconds, closeTo(125, 0.01));
      // Le lissage (moyenne des 5 dernières altitudes) retarde de 2 points : 8 cm au départ.
      expect(s.splits[0].eleDelta, closeTo(10, 0.1));
      expect(s.splits[1].eleDelta, closeTo(10, 1e-6));
      expect(s.splits.map((x) => x.index), [1, 2, 3]);
    });

    test('kilomètre sans aucune altitude mesurée : dénivelé inconnu, pas 0 (relecture S4 4.2)', () {
      // 4 m/s pendant 750 s ; altitude seulement sur le premier kilomètre.
      final a = activityOf(eastTrack(750, (_) => 4, ele: (m) => m <= 1000 ? 50 + m / 40 : null));
      final s = computeStats(a);
      expect(s.splits, hasLength(3));
      expect(s.splits[0].eleDelta, isNotNull);
      expect(s.splits[1].eleDelta, isNull);
      expect(s.splits[2].eleDelta, isNull);
    });

    test('temps de déplacement : un arrêt de 60 s ne compte pas dans le kilomètre', () {
      // 4 m/s, arrêt de 60 s à 1 500 m (t = 375 à 435), puis 4 m/s.
      final a = activityOf(eastTrack(560, (t) => t > 375 && t <= 435 ? 0 : 4));
      final s = computeStats(a);
      expect(s.moving, closeTo(500, 1));
      expect(s.splits[1].seconds, closeTo(250, 1));
      expect(s.elapsed, 560);
    });
  });

  group('meilleurs efforts', () {
    test('fenêtre glissante interpolée', () {
      // 4 m/s, sauf 5 m/s de t = 200 à 400 (1 000 m), sur 2 600 m.
      final a = activityOf(eastTrack(600, (t) => t > 200 && t <= 400 ? 5 : 4));
      final s = computeStats(a);
      expect(s.bestEfforts[1000], closeTo(200, 0.01));
      expect(s.bestEfforts[400], closeTo(80, 0.01));
      // 1 609 m : 1 000 m à 5 m/s + 609 m à 4 m/s.
      expect(s.bestEfforts[1609], closeTo(200 + 609 / 4, 0.01));
      expect(s.bestEfforts.containsKey(5000), isFalse);
    });

    test('cibles du vélo', () {
      final a = activityOf(eastTrack(1500, (_) => 8), sport: Sport.ride);
      final s = computeStats(a);
      expect(s.bestEfforts.keys, [5000, 10000]);
      expect(s.bestEfforts[10000], closeTo(1250, 0.01));
    });
  });

  group('vitesse, pauses, cardio', () {
    test('vitesse max : meilleure moyenne sur 30 s', () {
      expect(maxSpeedWindowSeconds, 30);
      // 3 s à 8 m/s au milieu d'une course à 4 m/s : dilués dans 30 s.
      final a = activityOf(eastTrack(120, (t) => t > 60 && t <= 63 ? 8 : 4));
      expect(computeStats(a).maxSpeed, closeTo((3 * 8 + 27 * 4) / 30, 1e-4));
      // Sortie plus courte que la fenêtre : vitesse moyenne active.
      final short = activityOf(eastTrack(20, (t) => t <= 10 ? 2 : 4));
      expect(computeStats(short).maxSpeed, closeTo((10 * 2 + 10 * 4) / 20, 1e-4));
    });

    test('vitesse max : un saut du bruit GPS au départ ne fait plus le maximum (essai S4 m4)', () {
      // Course régulière à 5:30 /km ; au départ, un point décalé de 8 m sur le côté ajoute
      // 2 × (√(v² + 8²) − v) ≈ 11 m. Sur 10 s, l'allure max tombait à 4:08 /km (essai) ;
      // sur 30 s, le surplus est dilué : un peu moins de 5:00, comme la courbe.
      const v = 1000 / 330;
      final points = eastTrack(330, (_) => v);
      final p = points[3];
      points[3] = TrackPoint(time: p.time, lat: p.lat + northDegrees(8), lon: p.lon);
      final extra = 2 * (math.sqrt(v * v + 64) - v);
      final max = computeStats(activityOf(points)).maxSpeed;
      expect(max, closeTo(v + extra / 30, 1e-3));
      expect(1000 / max, greaterThan(290)); // plus lente que 4:50 /km
      // La vitesse en direct reste lissée sur 10 s : le saut y paraît en entier.
      final live = LiveTracker(Sport.run);
      for (final q in points.take(12)) {
        live.add(q);
      }
      expect(live.snapshot.speed, closeTo(v + extra / 10, 1e-3));
    });

    test('pause automatique : arrêt de 30 s retiré, arrêt de 4 s compté', () {
      final long = activityOf(eastTrack(630, (t) => t > 300 && t <= 330 ? 0 : 3));
      expect(computeStats(long).moving, closeTo(600, 1));
      expect(computeStats(long, autoPause: false).moving, 630);
      final short = activityOf(eastTrack(604, (t) => t > 300 && t <= 304 ? 0 : 3));
      expect(computeStats(short).moving, 604);
    });

    test('pause manuelle : l\'écart ne compte ni en distance ni en temps', () {
      final before = eastTrack(100, (_) => 3);
      final after = eastTrack(
        100,
        (_) => 3,
        start: t0.add(const Duration(seconds: 400)),
      ).map((p) => TrackPoint(time: p.time, lat: p.lat + northDegrees(500), lon: p.lon)).toList();
      final pause = TimeRange(
        t0.add(const Duration(seconds: 100)),
        t0.add(const Duration(seconds: 400)),
      );
      final s = computeStats(activityOf([...before, ...after], pauses: [pause]));
      // 300 m + 300 m (la seconde moitié, 500 m plus au nord, est un peu plus courte).
      expect(s.distance, closeTo(600, 0.05));
      expect(s.moving, closeTo(200, 1e-9));
      expect(s.elapsed, 500);
    });

    test('cardio moyen et max ; sans cardio ni altitude : null', () {
      final a = activityOf(eastTrack(10, (_) => 3, hr: (t) => 140 + t));
      final s = computeStats(a);
      expect(s.avgHr, 145);
      expect(s.maxHr, 150);
      expect(s.elevationGain, isNull);
      expect(s.elevationProfile, isEmpty);
      final none = computeStats(activityOf(eastTrack(10, (_) => 3)));
      expect(none.avgHr, isNull);
    });

    test('un seul point : tout à zéro', () {
      final s = computeStats(activityOf(eastTrack(0, (_) => 3)));
      expect(s.distance, 0);
      expect(s.moving, 0);
      expect(s.splits, isEmpty);
      expect(s.bestEfforts, isEmpty);
    });
  });
}
