import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

/// Tuile OSM (x, y) d'un point au niveau [z] (formule de référence d'OpenStreetMap).
(int, int) _tile(double lat, double lon, int z) {
  final n = math.pow(2, z);
  final r = lat * math.pi / 180;
  final x = ((lon + 180) / 360 * n).floor();
  final y = ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n).floor();
  return (x, y);
}

void main() {
  test('un point : sa tuile OSM', () {
    final grid = buildHeat([
      [(lat0, lon0)],
    ]);
    final (x, y) = _tile(lat0, lon0, 16);
    expect(grid.counts, {HeatGrid.keyOf(x, y, 16): 1});
    expect(grid.cellOf(grid.counts.keys.single), (x, y));
    expect(grid.max, 1);
  });

  test('un tracé compte une fois par cellule ; deux tracés, deux fois', () {
    final track = [for (var i = 0; i < 50; i++) (lat0, lon0 + eastDegrees(i * 2.0))];
    final back = [...track, ...track.reversed];
    final grid = buildHeat([back, track]);
    expect(grid.counts.values.every((c) => c == 2), isTrue);
    expect(grid.max, 2);
  });

  test('cellules traversées entre deux points éloignés', () {
    // 5 km vers l'est d'un seul segment : toutes les tuiles entre les deux comptent.
    final end = lon0 + eastDegrees(5000);
    final grid = buildHeat([
      [(lat0, lon0), (lat0, end)],
    ]);
    final (x0, y) = _tile(lat0, lon0, 16);
    final (x1, _) = _tile(lat0, end, 16);
    expect(grid.counts.keys.toSet(), {for (var x = x0; x <= x1; x++) HeatGrid.keyOf(x, y, 16)});
  });

  test('antiméridien : pas de trait autour du globe (relecture S4 3.7)', () {
    final grid = buildHeat([
      [(0.0, 179.99), (0.0, -179.99)],
    ]);
    expect(grid.counts.length, lessThanOrEqualTo(2));
  });

  test('diagonale : chemin continu de tuiles voisines', () {
    final a = (lat0, lon0), b = (lat0 + northDegrees(3000), lon0 + eastDegrees(4000));
    final grid = buildHeat([
      [a, b],
    ], zoom: 15);
    final (ax, ay) = _tile(a.$1, a.$2, 15);
    final (bx, by) = _tile(b.$1, b.$2, 15);
    expect(grid.counts, hasLength((bx - ax).abs() + (ay - by).abs() + 1));
    expect(grid.counts.containsKey(HeatGrid.keyOf(bx, by, 15)), isTrue);
  });

  test('grille vide, points non finis ignorés, zoom hors limites', () {
    expect(buildHeat(const []).counts, isEmpty);
    expect(
      buildHeat([
        [(double.nan, 2.0)],
      ]).counts,
      isEmpty,
    );
    expect(() => buildHeat(const [], zoom: 25), throwsRangeError);
  });

  test('fixtures : la boucle et le vélo se croisent dans le bois', () {
    List<(double, double)> track(String f) => [
      for (final p in gpxFixture(f).points) (p.lat, p.lon),
    ];
    final grid = buildHeat([track('course_boucle_5km.gpx'), track('velo_aller_retour_20km.gpx')]);
    expect(grid.max, 2);
    expect(grid.zoom, 16);
  });
}
