import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_brouter.dart';

void main() {
  test('part repassée : nulle sur une boucle, presque tout sur un aller-retour', () {
    expect(repeatedShare(square(48, 2, 1000)), 0);
    // Autour du demi-tour et du départ, les 150 m voisins ne comptent pas comme un second passage.
    expect(repeatedShare(square(48, 2, 1000, back: true)), closeTo(0.85, 0.06));
    expect(repeatedShare(const []), 0);
    expect(repeatedShare([(lat: 48, lon: 2, ele: null)]), 0);
  });

  test('type proposé pour chaque sport ; bornes cohérentes', () {
    expect(CircuitKind.forSport(Sport.ride), CircuitKind.road);
    expect(CircuitKind.forSport(Sport.hike), CircuitKind.hike);
    expect(CircuitKind.forSport(Sport.other), CircuitKind.run);
    for (final k in CircuitKind.values) {
      expect(k.usualKm, inInclusiveRange(k.minKm, k.maxKm));
      if (k.sport == Sport.ride) expect((k.maxKm - k.minKm) % 5, 0); // curseur de 5 en 5
    }
  });

  test('JSON : aller-retour, valeurs inconnues comprises', () {
    final c = Circuit(
      kind: CircuitKind.trail,
      distance: 4000,
      gain: 12,
      paths: 0.3,
      points: [...square(48, 2, 1000), (lat: 48, lon: 2, ele: null)],
    );
    for (final one in [c, Circuit(kind: CircuitKind.road, distance: 1, points: const [])]) {
      final back = Circuit.fromJson(jsonDecode(jsonEncode(one.toJson())) as Map<String, Object?>);
      expect(back.toJson(), one.toJson());
      expect(back.points, one.points);
    }
  });

  test('GPX : tracé nommé, sans heures', () {
    final gpx = circuitToGpx(
      Circuit(kind: CircuitKind.road, distance: 4000, points: square(48, 2, 1000)),
      'Vélo & route',
    );
    expect(gpx, contains('<name>Vélo &amp; route</name>'));
    expect(gpx, contains('<type>cycling</type>'));
    expect('<trkpt'.allMatches(gpx), hasLength(5));
    expect(gpx, contains('<trkpt lat="48.0" lon="2.0"><ele>30.0</ele></trkpt>'));
    expect(gpx, isNot(contains('<time>')));
  });
}
