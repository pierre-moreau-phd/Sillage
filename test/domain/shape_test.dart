import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

void main() {
  test('forme : extrémités gardées, 64 points au plus, régulièrement espacés', () {
    // 1 000 points vers l'est, serrés au début (arrêt) puis espacés.
    final path = [
      for (var i = 0; i < 500; i++) (48.0, 2 + i * 1e-8),
      for (var i = 0; i < 500; i++) (48.0, 2.00001 + i * 1e-5),
    ];
    final shape = shapeOf(path)!;
    expect(shape.points.length, lessThanOrEqualTo(shapePoints));
    expect(shape.points.length, greaterThan(50));
    const half = 0.005 / 2 * 111194.9 * 0.669; // demi-largeur en mètres, à 48° nord
    expect(shape.points.first.$1, closeTo(-half, 1));
    expect(shape.points.last.$1, closeTo(half, 1));
    for (var i = 2; i < shape.points.length - 1; i++) {
      expect(shape.points[i].$1 - shape.points[i - 1].$1, closeTo(2 * half / 63, 1.5));
    }
  });

  test('forme : tracé vide, un seul point, tracé court', () {
    expect(shapeOf(const []), isNull);
    expect(shapeOf(const [(48, 2)])!.points, [(0.0, 0.0)]);
    expect(shapeOf(const [(48, 2), (48.001, 2), (48.002, 2)])!.points, hasLength(3));
  });

  test('deux formes superposées gardent leur écart réel', () {
    final a = shapeOf(const [(48, 2), (48.01, 2)])!;
    final b = shapeOf(const [(48.02, 2), (48.03, 2)])!;
    final moved = b.from(a.lat, a.lon);
    expect(moved.first.$2 - a.points.first.$2, closeTo(0.02 * 111194.9, 1));
    expect(moved.first.$1, closeTo(0, 1e-6));
  });

  test('secteur le plus fréquenté : voisins compris, vacances exclues', () {
    TrackShape at(double lat, double lon) => TrackShape(lat: lat, lon: lon, points: const []);
    final home = [at(49.95, 2.35), at(49.96, 2.36), at(49.97, 2.41)];
    final area = busiestArea([at(43.3, 5.4), ...home])!;
    expect(area.shapes, home);
    expect((area.lat, area.lon), (49.95, 2.35));
    expect(busiestArea(const []), isNull);
  });
}
