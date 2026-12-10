// Temps de segment (S5, relecture S4 3.2) : instant de passage = franchissement de la ligne
// perpendiculaire au segment à chaque extrémité ; un arrêt près d'un repère ne compte plus.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import '../../tool/parcours.dart' as gen;
import '../../tool/parcours/scenarios.dart';
import 'helpers.dart';

/// Point à [east] m à l'est et [north] m au nord de l'origine, [s] secondes après t0.
TrackPoint _pt(double s, double east, [double north = 0]) => TrackPoint(
  time: t0.add(Duration(microseconds: (s * 1e6).round())),
  lat: lat0 + northDegrees(north),
  lon: lon0 + eastDegrees(east),
);

/// Segment de vélo passant par les points ([east], [north]) en mètres.
Segment _segment(List<(double, double)> en, {Sport sport = Sport.ride}) {
  final path = [for (final (e, n) in en) (lat0 + northDegrees(n), lon0 + eastDegrees(e))];
  var length = 0.0;
  for (var i = 1; i < path.length; i++) {
    length += distanceMeters(path[i - 1].$1, path[i - 1].$2, path[i].$1, path[i].$2);
  }
  return Segment(id: 'seg', name: 'Montée', sport: sport, path: path, length: length);
}

/// Bruit d'arrêt de ±1 m, déterministe.
final _rng = math.Random(7);
double _jitter() => _rng.nextDouble() * 2 - 1;

/// Secondes des passages de [points] sur [s].
List<double> _times(Segment s, List<TrackPoint> points, {Sport sport = Sport.ride}) => [
  for (final e in findEfforts(s, activityOf(points, sport: sport))) e.seconds,
];

void main() {
  final climb = _segment([(0, 0), (1000, 0)]);

  test('photo de 120 s juste après l\'arrivée : ne compte pas (200 s, pas 270)', () {
    final pts = <TrackPoint>[];
    var t = 0.0;
    for (var x = -100.0; x <= 1005; x += 5, t++) {
      pts.add(_pt(t, x, 6));
    }
    for (var k = 0; k < 120; k++, t++) {
      pts.add(_pt(t, 1004 + _jitter(), _jitter()));
    }
    for (var x = 1010.0; x <= 1200; x += 5, t++) {
      pts.add(_pt(t, x, 6));
    }
    expect(_times(climb, pts).single, closeTo(200, 0.01));
  });

  test('attente de 120 s juste avant le départ : ne compte pas', () {
    final pts = <TrackPoint>[];
    var t = 0.0;
    for (var k = 0; k < 120; k++, t++) {
      pts.add(_pt(t, -4 + _jitter(), _jitter()));
    }
    for (var x = -3.0; x <= 1100; x += 5, t++) {
      pts.add(_pt(t, x, 6));
    }
    expect(_times(climb, pts).single, closeTo(200, 0.01));
  });

  test(
    'arrêt avant la ligne d\'arrivée, puis on la passe : l\'arrêt compte (pas encore arrivé)',
    () {
      final pts = <TrackPoint>[];
      var t = 0.0;
      for (var x = -100.0; x <= 990; x += 5, t++) {
        pts.add(_pt(t, x, 3));
      }
      for (var k = 0; k < 60; k++, t++) {
        pts.add(_pt(t, 993 + 0.3 * _jitter(), 3 + 0.3 * _jitter()));
      }
      for (var x = 995.0; x <= 1100; x += 5, t++) {
        pts.add(_pt(t, x, 3));
      }
      // 1000 m à 5 m/s, plus l'arrêt (60 s) et l'arrivée au pas d'avant (≈ 1 s).
      expect(_times(climb, pts).single, closeTo(261, 1));
    },
  );

  test('départ rejoint de côté après une attente au carrefour : l\'attente ne compte pas', () {
    final pts = <TrackPoint>[];
    var t = 0.0;
    for (var y = -60.0; y < -3; y += 5, t++) {
      pts.add(_pt(t, 0, y));
    }
    for (var k = 0; k < 60; k++, t++) {
      pts.add(_pt(t, 0.3 * _jitter(), -3 + 0.3 * _jitter()));
    }
    for (var x = 2.0; x <= 1100; x += 5, t++) {
      pts.add(_pt(t, x, 0));
    }
    // De l'attente (3 m au sud du départ) à 2 m sur le segment en 1 s, puis 5 m/s.
    expect(_times(climb, pts).single, closeTo(200, 1.5));
  });

  test('boucle de 400 m (départ = arrivée), 3 tours à 4 m/s : 3 passages de 100 s', () {
    const r = 400 / (2 * math.pi);
    final loop = _segment([
      for (var k = 0; k <= 80; k++)
        (r * math.sin(2 * math.pi * k / 80), r - r * math.cos(2 * math.pi * k / 80)),
    ], sport: Sport.run);
    final pts = [
      for (var s = 0; s <= 300; s++)
        _pt(
          s.toDouble(),
          r * math.sin(2 * math.pi * 4 * s / 400),
          r - r * math.cos(2 * math.pi * 4 * s / 400),
        ),
    ];
    final times = _times(loop, pts, sport: Sport.run);
    expect(times, hasLength(3));
    for (final s in times) {
      expect(s, closeTo(100, 0.5));
    }
  });

  test('segment de 20 m, point toutes les secondes à 5 m/s : 4 s', () {
    final short = _segment([(0, 0), (20, 0)]);
    final pts = [for (var x = -100.0; x <= 100; x += 5) _pt((x + 100) / 5, x, 3)];
    expect(_times(short, pts).single, closeTo(4, 0.01));
  });

  test('un point toutes les 20 s (enregistrement espacé) : 200 s', () {
    final pts = [for (var x = -200.0; x <= 1200; x += 100) _pt((x + 200) / 5, x)];
    expect(_times(climb, pts).single, closeTo(200, 0.01));
  });

  test('aller-retour au départ avant de partir : un passage, 200 s', () {
    final pts = <TrackPoint>[];
    var t = 0.0;
    for (var x = 0.0; x >= -50; x -= 5, t++) {
      pts.add(_pt(t, x, 3));
    }
    for (var x = -45.0; x <= 1050; x += 5, t++) {
      pts.add(_pt(t, x, 3));
    }
    expect(_times(climb, pts).single, closeTo(200, 0.01));
  });

  test('bruit GPS des courses B et C (100 tirages) : sans biais, au plancher du bruit', () {
    // Bruit AR(1) de 1,5 m par axe : l'écart type attendu de toute mesure par position est
    // 2σ / v (deux extrémités, deux tracés bruités) ≈ 0,95 s pour B et 1,08 s pour C.
    final all = scenarios();
    int index(String id) => all.indexWhere((s) => s.file == 'course_portion_$id.gpx');
    Activity draw(String id, int d) {
      final g = gen.generate(all[index(id)], index(id) + 1000 * d);
      return activityOf([
        for (final p in g.points) TrackPoint(time: p.time, lat: p.nLat, lon: p.nLon),
      ]);
    }

    for (final (id, theory) in [('b', 252.0), ('c', 288.0)]) {
      final errors = <double>[];
      for (var d = 1; d <= 100; d++) {
        final segment = segmentFromActivity(draw('a', d), 270, 486, 'p');
        errors.add(findEfforts(segment, draw(id, d)).single.seconds - theory);
      }
      final bias = errors.reduce((a, b) => a + b) / errors.length;
      final mae = errors.map((e) => e.abs()).reduce((a, b) => a + b) / errors.length;
      expect(bias.abs(), lessThan(0.3), reason: '$id : biais');
      expect(mae, lessThan(1), reason: '$id : erreur moyenne');
    }
  });
}
