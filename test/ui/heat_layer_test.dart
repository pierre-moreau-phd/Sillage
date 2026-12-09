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
}
