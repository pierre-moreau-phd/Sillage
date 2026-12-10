// Temps de segment sur les fichiers de l'essai S4 (M1) : segment pris sur la course A, temps
// de B (FIT) et C (GPX) comparés au temps vrai, tiré du générateur `tool/parcours.dart`.
//
// Deux références :
// - « théorie » : durée de A entre ses deux points × 7/6 (B) ou 4/3 (C), comme dans l'essai.
//   Elle suppose que les bornes du segment sont les vraies positions de A ; or ce sont ses
//   points GPS, décalés de ±1,5 m par le bruit (sur 270..485, le segment dessiné est 3,6 m plus
//   long que le vrai chemin de A : +1,1 s pour B, +1,3 s pour C, quelle que soit la méthode) ;
// - « juste » : temps vrai de B ou C entre les points du vrai parcours les plus proches des
//   bornes dessinées. L'écart à cette référence est l'erreur de la mesure elle-même.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/domain/domain.dart';

import '../../tool/parcours.dart' as gen;
import '../../tool/parcours/scenarios.dart';
import '../../tool/parcours/trace.dart' show Polyline, Sample;

Activity _load(String name) {
  final bytes = File('test/fixtures/$name').readAsBytesSync();
  return prepareActivity(
    parseActivityFile(name, bytes),
    autoPause: true,
    segments: const [],
  ).activity;
}

/// Abscisse du vrai parcours la plus proche du point [p], cherchée à ±25 m de [guess].
double _project(Polyline path, TrackPoint p, double guess) {
  const deg = 180 / math.pi;
  final x = (p.lon - frame.lon0) / deg * earthRadius * math.cos(frame.lat0 / deg);
  final y = (p.lat - frame.lat0) / deg * earthRadius;
  var best = guess, bestD = double.infinity;
  for (var s = guess - 25; s <= guess + 25; s += 0.01) {
    final q = path.at(s);
    final d = math.pow(q.$1 - x, 2) + math.pow(q.$2 - y, 2);
    if (d < bestD) (best, bestD) = (s, d.toDouble());
  }
  return best;
}

/// Instant (s) où les échantillons vrais passent l'abscisse [s].
double _timeAt(List<Sample> samples, double s) {
  final i = samples.indexWhere((x) => x.s >= s);
  final a = samples[i - 1], b = samples[i];
  return a.t + (s - a.s) / (b.s - a.s) * (b.t - a.t);
}

void main() {
  test('essai S4 : erreur de mesure sous le bruit propre du tracé, sans biais', () {
    final all = scenarios();
    int index(String id) => all.indexWhere((s) => s.file == 'course_portion_$id.gpx');
    final truth = {
      for (final id in ['a', 'b', 'c']) id: gen.generate(all[index(id)], index(id)),
    };
    final start = {
      for (final id in ['a', 'b', 'c']) id: all[index(id)].portionRange!.$1,
    };
    final a = _load('course_portion_a.gpx');
    final runs = {'b': _load('course_portion_b.fit'), 'c': _load('course_portion_c.gpx')};
    final errors = <double>[];
    final report = StringBuffer();
    // 270..485 : le segment créé à l'écran pendant l'essai (803 m) ; puis 5 autres bornes.
    for (final (i0, i1) in [
      (270, 485),
      (270, 486),
      (272, 483),
      (275, 480),
      (280, 470),
      (300, 450),
    ]) {
      final segment = segmentFromActivity(a, i0, i1, 'Portion');
      final s0 = _project(all[index('a')].path, a.points[i0], truth['a']!.samples[i0].s);
      final s1 = _project(all[index('a')].path, a.points[i1], truth['a']!.samples[i1].s);
      for (final id in ['b', 'c']) {
        final shift = start[id]! - start['a']!;
        final samples = truth[id]!.samples;
        final fair = _timeAt(samples, s1 + shift) - _timeAt(samples, s0 + shift);
        final measured = findEfforts(segment, runs[id]!).single.seconds;
        errors.add(measured - fair);
        report.writeln(
          '$i0..$i1 $id : ${measured.toStringAsFixed(2)} s, juste ${fair.toStringAsFixed(2)}',
        );
      }
    }
    // Bruit propre de B ou C à chaque borne : écart type √2·σ/v ≈ 0,67 s (B) et 0,76 s (C).
    final bias = errors.reduce((x, y) => x + y) / errors.length;
    expect(bias.abs(), lessThan(0.2), reason: '$report');
    expect(
      errors.where((e) => e.abs() < 0.5),
      hasLength(greaterThanOrEqualTo(10)),
      reason: '$report',
    );
    expect(errors.every((e) => e.abs() < 1.1), isTrue, reason: '$report');
  });
}
