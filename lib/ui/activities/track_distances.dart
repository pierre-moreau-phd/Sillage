/// Distances cumulées le long d'un tracé : passer d'une distance choisie à un point.
library;

import '../../domain/domain.dart';

/// Distance depuis le départ de chaque point (haversine entre points consécutifs, comme
/// `segmentFromActivity` mesure la longueur d'un segment).
class TrackDistances {
  /// Mesure [points] (jamais vide).
  TrackDistances(List<TrackPoint> points) : cumulative = _cumulate(points);

  /// Distance depuis le départ, en mètres, de chaque point.
  final List<double> cumulative;

  /// Longueur totale, en mètres.
  double get total => cumulative.last;

  static List<double> _cumulate(List<TrackPoint> p) {
    final out = List<double>.filled(p.length, 0);
    for (var i = 1; i < p.length; i++) {
      out[i] = out[i - 1] + distanceMeters(p[i - 1].lat, p[i - 1].lon, p[i].lat, p[i].lon);
    }
    return out;
  }

  /// Indice du point le plus proche de la distance [meters] (dichotomie).
  int indexAt(double meters) {
    var lo = 0, hi = cumulative.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (cumulative[mid] < meters) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0 && (meters - cumulative[lo - 1]) <= (cumulative[lo] - meters)) return lo - 1;
    return lo;
  }
}
