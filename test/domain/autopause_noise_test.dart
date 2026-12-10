// Pause automatique avec un GPS bruité (relecture S4 3.4, essai `domaine/s1b_autopause.dart`) :
// un saut du bruit pendant un arrêt ne casse plus la suite lente.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

/// Temps de déplacement moyen sur 30 tirages : 100 s à [speed] m/s, arrêt de 60 s, 140 s ;
/// bruit AR(1) de 2 m par axe, corrélation [rho] d'une seconde à l'autre.
double _meanMoving(Sport sport, double speed, double rho) {
  var total = 0.0;
  const draws = 30;
  for (var seed = 0; seed < draws; seed++) {
    final rnd = math.Random(seed);
    double gauss() =>
        math.sqrt(-2 * math.log(1 - rnd.nextDouble())) * math.cos(2 * math.pi * rnd.nextDouble());
    final innovation = 2 * math.sqrt(1 - rho * rho);
    var x = 0.0, nx = 0.0, ny = 0.0;
    final points = <TrackPoint>[];
    for (var t = 0; t <= 300; t++) {
      nx = rho * nx + innovation * gauss();
      ny = rho * ny + innovation * gauss();
      if (t > 0 && (t <= 100 || t > 160)) x += speed;
      points.add(
        TrackPoint(
          time: t0.add(Duration(seconds: t)),
          lat: lat0 + northDegrees(ny),
          lon: lon0 + eastDegrees(x + nx),
        ),
      );
    }
    total += computeStats(activityOf(cleanTrack(points, sport), sport: sport)).moving;
  }
  return total / draws;
}

void main() {
  test('arrêt de 60 s, GPS bruité : retiré en marche comme en course (vrai : 240 s)', () {
    // Avant S5 : marche 291 s (ρ 0,95) et 299 s (ρ 0,9) ; course 267 s (ρ 0,9).
    expect(_meanMoving(Sport.walk, 1.3, 0.98), closeTo(240, 4));
    expect(_meanMoving(Sport.walk, 1.3, 0.95), closeTo(240, 12));
    expect(_meanMoving(Sport.walk, 1.3, 0.9), lessThan(265));
    expect(_meanMoving(Sport.run, 3, 0.9), closeTo(240, 4));
    expect(_meanMoving(Sport.ride, 6, 0.9), closeTo(240, 2));
  });
}
