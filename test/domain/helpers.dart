// Outils communs aux tests du domaine : fixtures et tracés synthétiques.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sillage/domain/domain.dart';

/// Contenu texte d'une fixture de `test/fixtures/`.
String fixtureText(String name) => File('test/fixtures/$name').readAsStringSync();

/// Octets d'une fixture de `test/fixtures/`.
Uint8List fixtureBytes(String name) => File('test/fixtures/$name').readAsBytesSync();

/// Activité lue d'un GPX de `test/fixtures/`.
Activity gpxFixture(String name) => parseGpx(fixtureText(name));

/// Départ commun des tracés synthétiques.
final DateTime t0 = DateTime.utc(2026, 11, 2, 7, 30);

/// Latitude et longitude d'origine des tracés synthétiques (bois de Vincennes).
const double lat0 = 48.834, lon0 = 2.44;

/// Degrés de longitude pour [meters] vers l'est à la latitude [lat0].
double eastDegrees(double meters) =>
    meters / (earthRadius * math.cos(lat0 * math.pi / 180)) * 180 / math.pi;

/// Degrés de latitude pour [meters] vers le nord.
double northDegrees(double meters) => meters / earthRadius * 180 / math.pi;

/// Tracé synthétique vers l'est : un point par [step] secondes, la vitesse (m/s) au temps t
/// donnée par [speed] ; altitude [ele] (fonction de la distance) si fournie.
List<TrackPoint> eastTrack(
  int seconds,
  double Function(int t) speed, {
  int step = 1,
  double? Function(double meters)? ele,
  int? Function(int t)? hr,
  DateTime? start,
}) {
  final out = <TrackPoint>[];
  var x = 0.0;
  for (var t = 0; t <= seconds; t += step) {
    if (t > 0) x += speed(t) * step;
    out.add(
      TrackPoint(
        time: (start ?? t0).add(Duration(seconds: t)),
        lat: lat0,
        lon: lon0 + eastDegrees(x),
        ele: ele?.call(x),
        hr: hr?.call(t),
      ),
    );
  }
  return out;
}

/// Activité synthétique de points déjà propres.
Activity activityOf(
  List<TrackPoint> points, {
  Sport sport = Sport.run,
  List<TimeRange> pauses = const [],
  String id = '0123456789abcdef',
}) => Activity(
  id: id,
  sport: sport,
  name: 'Essai',
  start: points.first.time,
  points: points,
  pauses: pauses,
  source: ActivitySource.record,
);
