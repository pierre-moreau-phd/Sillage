import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sillage/data/heat_data.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/heat/heat_layer.dart';

void main() {
  test('une case tombe là où flutter_map projette le coin de sa tuile', () {
    final camera = MapCamera(
      crs: const Epsg3857(),
      center: const LatLng(48.834, 2.44),
      zoom: 13.4,
      rotation: 0,
      nonRotatedSize: const Size(400, 800),
    );
    final scale = heatScale(camera.zoom, heatZoom);
    for (final (x, y) in [(132849, 90190), (132900, 90150), (132700, 90300)]) {
      final expected = camera.getOffsetFromOrigin(tileCorner(x, y, heatZoom));
      final mine = Offset(x * scale, y * scale) - camera.pixelOrigin;
      expect((mine - expected).distance, lessThan(0.01));
    }
  });

  test('cases : somme des sports, niveaux logarithmiques, cadre', () {
    const k = HeatGrid.keyOf;
    final run = HeatGrid(zoom: 18, counts: {k(10, 20, 18): 1, k(11, 20, 18): 8});
    final ride = HeatGrid(zoom: 18, counts: {k(11, 20, 18): 8, k(12, 21, 18): 4});
    final cells = HeatCells.of([run, ride]);
    expect(cells.length, 3);
    expect(cells.max, 16);
    final level = {
      for (var i = 0; i < cells.length; i++) (cells.xs[i], cells.ys[i]): cells.levels[i],
    };
    expect(level[(11, 20)], HeatCells.levelCount - 1);
    expect(level[(10, 20)], 0);
    expect(level[(12, 21)], 3); // log 4 / log 16 = 0,5 → niveau 2,5 arrondi à 3
    final b = cells.bounds!;
    expect(b.northWest.longitude, closeTo(tileCorner(10, 20, 18).longitude, 1e-9));
    expect(b.southEast.latitude, closeTo(tileCorner(13, 22, 18).latitude, 1e-9));
    expect(HeatCells.of(const []).bounds, isNull);
  });

  test('vue de départ : la zone qui cumule le plus de passages, pas l\'emprise de tout', () {
    // Essai S4, M2 : Amiens et Vincennes dans la même vue, cases illisibles.
    const size = 1 << 18;
    int key(int x, int y) => x * size + y;
    final amiens = HeatGrid(zoom: 18, counts: {key(1000, 1000): 1, key(1001, 1000): 1});
    final vincennes = HeatGrid(
      zoom: 18,
      counts: {
        for (var i = 0; i < 40; i++) key(5000 + i, 9000): 3,
        key(5100, 9050): 1, // même zone : moins de 6 km plus loin
      },
    );
    final cells = HeatCells.of([amiens, vincennes]);
    final focus = cells.focus!, all = cells.bounds!;
    expect(focus.northWest.longitude, closeTo(tileCorner(5000, 9000, 18).longitude, 1e-9));
    expect(focus.southEast.longitude, closeTo(tileCorner(5101, 9051, 18).longitude, 1e-9));
    expect(all.northWest.longitude, closeTo(tileCorner(1000, 1000, 18).longitude, 1e-9));
    // Une seule zone : la vue de départ est le cadre de tout.
    final one = HeatCells.of([vincennes]);
    expect(one.focus!.northWest, one.bounds!.northWest);
    expect(one.focus!.southEast, one.bounds!.southEast);
    expect(HeatCells.of(const []).focus, isNull);
  });
}
