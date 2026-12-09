import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

TrackPoint _p(int s, double east, {double? accuracy, double lat = lat0}) => TrackPoint(
  time: t0.add(Duration(seconds: s)),
  lat: lat,
  lon: lon0 + eastDegrees(east),
  accuracy: accuracy,
);

void main() {
  group('distanceMeters', () {
    test('un degré de latitude = π R / 180', () {
      expect(distanceMeters(0, 0, 1, 0), closeTo(earthRadius * 3.141592653589793 / 180, 1e-6));
    });

    test('100 m vers l\'est à Paris, symétrique, nulle sur place', () {
      final d = distanceMeters(lat0, lon0, lat0, lon0 + eastDegrees(100));
      expect(d, closeTo(100, 1e-6));
      expect(distanceMeters(lat0, lon0 + eastDegrees(100), lat0, lon0), closeTo(d, 1e-9));
      expect(distanceMeters(lat0, lon0, lat0, lon0), 0);
    });

    test('antipodes : demi-circonférence', () {
      expect(distanceMeters(0, 0, 0, 180), closeTo(earthRadius * 3.141592653589793, 1e-3));
    });
  });

  group('cleanTrack', () {
    test('retire précision > 25 m, garde 25 m et sans précision', () {
      final raw = [
        _p(0, 0, accuracy: 5),
        _p(1, 3, accuracy: 25.1),
        _p(2, 6, accuracy: 25),
        _p(3, 9),
      ];
      expect(cleanTrack(raw, Sport.run).map((p) => p.time.second), [0, 2, 3]);
    });

    test('saut impossible retiré selon le sport (course 12 m/s, vélo 30 m/s)', () {
      final raw = [_p(0, 0), _p(1, 20), _p(2, 22), _p(3, 28)];
      expect(cleanTrack(raw, Sport.run).map((p) => p.time.second), [0, 2, 3]);
      expect(cleanTrack(raw, Sport.ride), hasLength(4));
      // Marche : 5 m/s au plus.
      expect(cleanTrack([_p(0, 0), _p(1, 6), _p(2, 8)], Sport.walk).map((p) => p.time.second), [
        0,
        2,
      ]);
    });

    test('doublon de temps : le premier est gardé', () {
      final first = _p(1, 3), second = _p(1, 4);
      final out = cleanTrack([_p(0, 0), first, second, _p(2, 6)], Sport.run);
      expect(out, [_p(0, 0), first, _p(2, 6)]);
    });

    test('remis dans l\'ordre du temps, stable à instant égal', () {
      final a = _p(1, 3), b = _p(1, 3.5);
      final out = cleanTrack([_p(2, 6), a, _p(0, 0), b], Sport.run);
      expect(out, [_p(0, 0), a, _p(2, 6)]);
    });

    test('coordonnées impossibles retirées', () {
      final raw = [
        _p(0, 0),
        TrackPoint(time: t0.add(const Duration(seconds: 1)), lat: double.nan, lon: 2),
        TrackPoint(time: t0.add(const Duration(seconds: 2)), lat: 91, lon: 2),
        _p(3, 9),
      ];
      expect(cleanTrack(raw, Sport.run), [_p(0, 0), _p(3, 9)]);
    });

    test('vide reste vide', () {
      expect(cleanTrack(const [], Sport.run), isEmpty);
    });
  });
}
