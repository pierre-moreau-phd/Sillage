// Génère les sorties GPX synthétiques de `test/fixtures/` et leur README.
//
//   dart run tool/parcours.dart
//
// Dart pur, déterministe (graine fixe) : relancer redonne exactement les mêmes fichiers.

import 'dart:io';

import 'parcours/formats.dart';
import 'parcours/readme.dart';
import 'parcours/scenarios.dart';
import 'parcours/trace.dart';

/// Graine de tout le bruit GPS.
const seed = 20261209;

/// Bruit horizontal : écart type par axe (m) ; bruit d'altitude : écart type (m).
const horizontalSigma = 1.5, altitudeSigma = 0.8;

void main() {
  final dir = Directory('test/fixtures')..createSync(recursive: true);
  final results = <Generated>[];
  final all = scenarios();
  for (var i = 0; i < all.length; i++) {
    final g = generate(all[i], i);
    File('${dir.path}/${g.scenario.file}').writeAsStringSync(toGpxText(g));
    results.add(g);
    stdout.writeln(
      '${g.scenario.file} : ${g.points.length} points, '
      '${g.referenceDistance.toStringAsFixed(1)} m sans bruit, '
      '${g.noisyDistance.toStringAsFixed(1)} m avec bruit',
    );
  }
  final formats = writeFormatFixtures(dir, results, toGpxText);
  File('${dir.path}/README.md').writeAsStringSync(readme(results) + formats);
  stdout.writeln('README écrit dans ${dir.path}/README.md');
}

/// Simule [sc] et ajoute le bruit de graine `seed + 7919 × index`.
Generated generate(Scenario sc, int index) {
  final samples = simulate(sc.path, sc.speed, stops: sc.stops);
  final rng = Rng(seed + 7919 * index);
  final nx = Ar1(rng, sigma: horizontalSigma);
  final ny = Ar1(rng, sigma: horizontalSigma);
  final ne = Ar1(rng, sigma: altitudeSigma);
  final points = <GenPoint>[];
  for (final sample in samples) {
    final xy = sc.path.at(sample.s);
    final (lat, lon) = frame.toLatLon(xy);
    final (nLat, nLon) = frame.toLatLon((xy.$1 + nx.next(), xy.$2 + ny.next()));
    final ele = altitudeAt(xy);
    points.add((
      time: sc.start.add(Duration(seconds: sample.t)),
      lat: lat,
      lon: lon,
      ele: ele,
      // Valeurs bruitées arrondies comme dans le fichier (7 décimales, 0,1 m).
      nLat: _round(nLat, 7),
      nLon: _round(nLon, 7),
      nEle: _round(ele + ne.next(), 1),
    ));
  }
  return Generated(sc, samples, points);
}

double _round(double v, int decimals) => double.parse(v.toStringAsFixed(decimals));

/// Texte GPX 1.1 d'une sortie générée (points bruités) ; sans `type` si [withType] est faux,
/// limité aux [count] premiers points si donné.
String toGpxText(Generated g, {bool withType = true, int? count}) {
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<gpx version="1.1" creator="Sillage tool/parcours.dart" '
      'xmlns="http://www.topografix.com/GPX/1/1">',
    )
    ..writeln('  <metadata><time>${_iso(g.scenario.start)}</time></metadata>')
    ..writeln('  <trk>')
    ..writeln('    <name>${g.scenario.name}</name>');
  if (withType) b.writeln('    <type>${g.scenario.gpxType}</type>');
  b.writeln('    <trkseg>');
  for (final p in g.points.take(count ?? g.points.length)) {
    b.writeln(
      '      <trkpt lat="${p.nLat.toStringAsFixed(7)}" lon="${p.nLon.toStringAsFixed(7)}">'
      '<ele>${p.nEle.toStringAsFixed(1)}</ele><time>${_iso(p.time)}</time></trkpt>',
    );
  }
  b
    ..writeln('    </trkseg>')
    ..writeln('  </trk>')
    ..writeln('</gpx>');
  return b.toString();
}

String _iso(DateTime t) => '${t.toUtc().toIso8601String().split('.').first}Z';
