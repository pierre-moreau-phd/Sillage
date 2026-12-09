/// Géométrie sur la sphère terrestre.
library;

import 'dart:math' as math;

/// Rayon terrestre utilisé partout (rayon moyen WGS84), en mètres.
///
/// Les distances de référence de `test/fixtures/README.md` sont calculées avec ce rayon.
const double earthRadius = 6371008.8;

const double _rad = math.pi / 180;

/// Distance entre deux points, en mètres : formule de haversine sur une sphère de rayon
/// [earthRadius]. Coordonnées en degrés WGS84.
double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  final sinLat = math.sin((lat2 - lat1) * _rad / 2);
  final sinLon = math.sin((lon2 - lon1) * _rad / 2);
  final h = sinLat * sinLat + math.cos(lat1 * _rad) * math.cos(lat2 * _rad) * sinLon * sinLon;
  return 2 * earthRadius * math.asin(math.sqrt(math.min(1, h)));
}
