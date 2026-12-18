// Faux serveur BRouter (lot S10) : rend un carré dont la longueur suit l'éloignement demandé.

import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sillage/data/circuits/brouter_api.dart';
import 'package:sillage/data/circuits/circuit_finder.dart';
import 'package:sillage/domain/domain.dart';

/// Degrés de latitude d'un mètre.
const _degree = 180 / math.pi / earthRadius;

/// Carré de [side] mètres au départ de ([lat], [lon]) ; [back] : aller et retour sur un côté.
List<CircuitPoint> square(double lat, double lon, double side, {bool back = false}) {
  final dy = side * _degree, dx = dy / math.cos(lat * math.pi / 180);
  return [
    (lat: lat, lon: lon, ele: 30),
    (lat: lat + dy, lon: lon, ele: 42),
    if (!back) (lat: lat + dy, lon: lon + dx, ele: 40),
    if (!back) (lat: lat, lon: lon + dx, ele: 35),
    (lat: lat, lon: lon, ele: 30),
  ];
}

/// Réponse GeoJSON de BRouter pour [points], longue de [length] mètres.
String brouterBody(List<CircuitPoint> points, double length) => jsonEncode({
  'type': 'FeatureCollection',
  'features': [
    {
      'type': 'Feature',
      'properties': {
        'track-length': '${length.round()}',
        'filtered ascend': '12',
        'messages': [
          ['Longitude', 'Latitude', 'Distance', 'WayTags'],
          ['1', '2', '600', 'highway=residential surface=asphalt'],
          ['1', '2', '200', 'highway=track'],
          ['1', '2', '100', 'highway=path surface=paved'],
          ['1', '2', '100', 'highway=footway surface=gravel'],
        ],
      },
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          for (final p in points) [p.lon, p.lat, p.ele],
        ],
      },
    },
  ],
});

/// Faux serveur ; [script] : réponses forcées, servies avant les boucles.
class FakeBrouter {
  /// Longueur d'une boucle pour un éloignement de 1.
  double ratio = 5;

  /// Vrai : la boucle est un aller-retour.
  bool Function(int heading) back = (_) => false;

  /// Réponses forcées, dans l'ordre.
  final script = <http.Response>[];

  /// Requêtes reçues.
  final requests = <Map<String, String>>[];

  /// Client à donner à `BrouterApi`.
  late final http.Client client = MockClient((request) async {
    final q = request.url.queryParameters;
    requests.add(q);
    if (script.isNotEmpty) return script.removeAt(0);
    final [lon, lat] = q['lonlats']!.split(',').map(double.parse).toList();
    final heading = int.parse(q['roundTripStartDirection']!);
    final length = int.parse(q['roundTripDistance']!) * ratio;
    final only = back(heading);
    // Un peu plus longue à chaque cap : des boucles distinctes.
    final real = length + heading / 10;
    return http.Response(
      brouterBody(square(lat, lon, real / (only ? 2 : 4), back: only), real),
      200,
    );
  });

  /// Recherche branchée sur ce serveur, sans attente.
  late final CircuitFinder finder = CircuitFinder(BrouterApi(client: client), pause: Duration.zero);
}
