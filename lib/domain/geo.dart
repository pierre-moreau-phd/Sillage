/// Géométrie sur la sphère terrestre.
library;

/// Rayon terrestre utilisé partout (rayon moyen WGS84), en mètres.
///
/// Les distances de référence de `test/fixtures/README.md` sont calculées avec ce rayon.
const double earthRadius = 6371008.8;

/// Distance entre deux points, en mètres : formule de haversine sur une sphère de rayon
/// [earthRadius]. Coordonnées en degrés WGS84.
double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  throw UnimplementedError();
}
