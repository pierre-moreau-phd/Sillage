import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

void main() {
  test('échelle de couleur : propre à la sortie, du lent au rapide', () {
    // 10 min à 2,5 m/s puis 10 min à 4 m/s.
    final i = computeInsights(activityOf(eastTrack(1200, (t) => t <= 600 ? 2.5 : 4)));
    final (slow, fast) = i.speedRange!;
    expect(slow, closeTo(2.5, 0.01));
    expect(fast, closeTo(4, 0.01));
    expect(i.levels[300], closeTo(0, 0.01));
    expect(i.levels[900], closeTo(1, 0.01));
    expect(i.levels[600], closeTo(0.5, 0.05)); // moyenne centrée : à cheval sur le changement
    expect(i.levels, hasLength(1201));
  });

  test('sortie régulière : échelle élargie, tout le tracé au milieu', () {
    final i = computeInsights(activityOf(eastTrack(600, (_) => 3)));
    final (slow, fast) = i.speedRange!;
    expect(fast - slow, closeTo(minSpeedSpread * 3, 0.01));
    expect(i.levels[300], closeTo(0.5, 0.05));
  });

  test('arrêt : sans vitesse ni couleur, et il ne ralentit pas ses voisins', () {
    final i = computeInsights(activityOf(eastTrack(600, (t) => t > 200 && t <= 260 ? 0 : 3)));
    expect(i.levels[230], isNull);
    expect(i.speeds[190], closeTo(3, 0.1));
    expect(i.speeds[275], closeTo(3, 0.1));
  });

  test('points espacés de 60 s : une vitesse quand même', () {
    final i = computeInsights(activityOf(eastTrack(1200, (_) => 3, step: 60)));
    expect(i.speeds.whereType<double>(), everyElement(closeTo(3, 0.01)));
  });

  test('pente de 5 % : allure à plat plus rapide selon Minetti ; à plat, la même', () {
    final up = computeInsights(activityOf(eastTrack(900, (_) => 3, ele: (m) => 50 + m * 0.05)));
    expect(up.flatSpeed! / 3, closeTo(4.6852 / 3.6, 0.01));
    final flat = computeInsights(activityOf(eastTrack(900, (_) => 3, ele: (_) => 50)));
    expect(flat.flatSpeed, closeTo(3, 0.01));
    expect(flat.minElevation, 50);
    // Sans altitude, ou à vélo : pas d'équivalent.
    expect(computeInsights(activityOf(eastTrack(900, (_) => 3))).flatSpeed, isNull);
    final ride = activityOf(eastTrack(900, (_) => 3, ele: (_) => 50), sport: Sport.ride);
    expect(computeInsights(ride).flatSpeed, isNull);
  });

  test('moitiés de la distance et dérive cardiaque', () {
    // Allure constante, cardio de 140 puis 154 : dérive de 1 − 140/154 = 9,1 %.
    final drift = computeInsights(
      activityOf(eastTrack(1800, (_) => 3, hr: (t) => t <= 900 ? 140 : 154)),
    );
    expect(drift.hrDrift, closeTo(1 - 140 / 154, 0.001));
    expect(drift.halves!.$1, closeTo(3, 0.01));
    expect(drift.splitHr.first, 140);
    expect(drift.hrProfile.last.$2, 154);

    final faster = computeInsights(activityOf(eastTrack(1000, (t) => t <= 500 ? 2 : 4)));
    expect(faster.halves!.$1, lessThan(faster.halves!.$2));
    // Trop court pour une dérive ; trop court pour des moitiés.
    expect(faster.hrDrift, isNull);
    expect(computeInsights(activityOf(eastTrack(300, (_) => 3))).halves, isNull);
  });

  test('cardio troué : pas de dérive', () {
    final i = computeInsights(
      activityOf(eastTrack(1800, (_) => 3, hr: (t) => t.isEven ? 140 : null)),
    );
    expect(i.hrDrift, isNull);
  });

  test('répartition : six tranches au plus entre deux ouvertes, tout le temps compté', () {
    final i = computeInsights(activityOf(eastTrack(1200, (t) => t <= 600 ? 2.5 : 4)));
    final bands = speedBands(i, pace: true);
    expect(bands.length, lessThanOrEqualTo(8));
    expect(bands.fold(0.0, (s, b) => s + b.seconds), closeTo(1200, 2));
    final slow = bands.firstWhere((b) => (b.from ?? 0) <= 400 && 400 < (b.to ?? 9999));
    expect(slow.seconds, greaterThan(500)); // 2,5 m/s = 400 s/km
    expect(speedBands(i, pace: false).first.to, isNotNull);
    expect(speedBands(const ActivityInsights(speeds: [], seconds: []), pace: true), isEmpty);
  });
}
