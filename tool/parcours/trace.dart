// Géométrie, mouvement simulé et bruit GPS pour `tool/parcours.dart` (Dart pur).
//
// Les tracés sont dessinés en mètres dans un plan local (x vers l'est, y vers le nord) autour
// d'une origine, puis convertis en degrés. Le bruit est déterministe (graine fixe).

import 'dart:math' as math;

/// Rayon terrestre (rayon moyen WGS84), le même que `lib/domain/geo.dart`.
const double earthRadius = 6371008.8;

/// Point du plan local, en mètres.
typedef Xy = (double x, double y);

/// Ligne brisée dans le plan local, avec ses distances cumulées.
class Polyline {
  /// Crée une ligne à partir de ses sommets (au moins deux).
  Polyline(this.points) : cumul = _cumulate(points);

  /// Sommets.
  final List<Xy> points;

  /// Distance cumulée au sommet i, en mètres.
  final List<double> cumul;

  /// Longueur, en mètres.
  double get length => cumul.last;

  static List<double> _cumulate(List<Xy> pts) {
    final out = <double>[0];
    for (var i = 1; i < pts.length; i++) {
      out.add(out.last + _dist(pts[i - 1], pts[i]));
    }
    return out;
  }

  /// Position à la distance [s] le long de la ligne (bornée aux extrémités).
  Xy at(double s) {
    if (s <= 0) return points.first;
    if (s >= length) return points.last;
    var lo = 0, hi = cumul.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) ~/ 2;
      if (cumul[mid] <= s) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final f = (s - cumul[lo]) / (cumul[hi] - cumul[lo]);
    final (ax, ay) = points[lo];
    final (bx, by) = points[hi];
    return (ax + (bx - ax) * f, ay + (by - ay) * f);
  }

  /// Cette ligne suivie de [other] (le point de jonction n'est pas doublé).
  Polyline then(Polyline other) => Polyline([...points, ...other.points.skip(1)]);

  /// La même ligne parcourue en sens inverse.
  Polyline reversed() => Polyline(points.reversed.toList());
}

double _dist((double, double) a, (double, double) b) {
  final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
  return math.sqrt(dx * dx + dy * dy);
}

/// Ligne droite par segments entre des points de passage.
Polyline line(List<Xy> waypoints) => Polyline(waypoints);

/// Courbe paramétrée [f] sur u ∈ [0, 1], échantillonnée en [steps] segments.
Polyline curve(Xy Function(double u) f, {int steps = 4000}) =>
    Polyline([for (var i = 0; i <= steps; i++) f(i / steps)]);

/// Arrêt de [seconds] secondes dès que la distance [at] est atteinte.
typedef Stop = ({double at, int seconds});

/// Un échantillon du mouvement : temps écoulé (s) et distance le long du tracé (m).
typedef Sample = ({int t, double s});

/// Avance le long de [path] par pas de 1 s à la vitesse [speed] (m/s, fonction de la
/// distance), avec des [stops]. Le dernier échantillon est exactement au bout du tracé.
List<Sample> simulate(
  Polyline path,
  double Function(double s) speed, {
  List<Stop> stops = const [],
}) {
  final out = <Sample>[(t: 0, s: 0)];
  final pending = [...stops]..sort((a, b) => a.at.compareTo(b.at));
  var s = 0.0;
  var t = 0;
  while (s < path.length) {
    final next = s + speed(s);
    // Tolérance d'arrondi : un dernier pas de 1e-9 m ne doit pas ajouter une seconde.
    s = next >= path.length - 1e-6 ? path.length : next;
    t++;
    out.add((t: t, s: s));
    while (pending.isNotEmpty && s >= pending.first.at) {
      for (var i = 0; i < pending.first.seconds; i++) {
        t++;
        out.add((t: t, s: s));
      }
      pending.removeAt(0);
    }
  }
  return out;
}

/// Générateur pseudo-aléatoire Mulberry32 : identique d'une version de Dart à l'autre.
class Rng {
  /// Crée un générateur à partir d'une graine.
  Rng(int seed) : _state = seed & 0xFFFFFFFF;

  int _state;

  static int _imul(int a, int b) => (a * b) & 0xFFFFFFFF;

  /// Nombre uniforme dans [0, 1[.
  double next() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _state;
    t = _imul(t ^ (t >>> 15), t | 1);
    t = (t ^ (t + _imul(t ^ (t >>> 7), t | 61))) & 0xFFFFFFFF;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF) / 4294967296;
  }

  /// Tirage normal centré réduit (Box-Muller).
  double gaussian() {
    final u1 = 1 - next(), u2 = next();
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
  }
}

/// Bruit autorégressif d'ordre 1 : écart type [sigma] (m), corrélation [phi] d'une seconde à
/// l'autre. Un bruit GPS réel dérive lentement ; un bruit blanc gonflerait la distance.
class Ar1 {
  /// Crée un bruit, tiré dès le départ dans sa loi stationnaire.
  Ar1(this._rng, {required this.sigma, this.phi = 0.98}) : _value = sigma * _rng.gaussian();

  final Rng _rng;

  /// Écart type stationnaire, en mètres.
  final double sigma;

  /// Corrélation entre deux secondes consécutives.
  final double phi;

  double _value;

  /// Valeur suivante.
  double next() {
    _value = phi * _value + sigma * math.sqrt(1 - phi * phi) * _rng.gaussian();
    return _value;
  }
}

/// Point final d'une sortie générée : temps, coordonnées sans bruit et avec bruit, altitudes.
typedef GenPoint = ({
  DateTime time,
  double lat,
  double lon,
  double ele,
  double nLat,
  double nLon,
  double nEle,
});

/// Projection du plan local vers WGS84 autour de l'origine ([lat0], [lon0]).
class LocalFrame {
  /// Crée un repère local.
  const LocalFrame(this.lat0, this.lon0);

  /// Latitude de l'origine, en degrés.
  final double lat0;

  /// Longitude de l'origine, en degrés.
  final double lon0;

  /// Coordonnées (latitude, longitude) en degrés du point (x, y) en mètres.
  (double, double) toLatLon(Xy p) {
    const deg = 180 / math.pi;
    final lat = lat0 + p.$2 / earthRadius * deg;
    final lon = lon0 + p.$1 / (earthRadius * math.cos(lat0 / deg)) * deg;
    return (lat, lon);
  }
}

/// Distance de haversine entre deux points (degrés), en mètres.
double haversine(double lat1, double lon1, double lat2, double lon2) {
  const rad = math.pi / 180;
  final dLat = (lat2 - lat1) * rad, dLon = (lon2 - lon1) * rad;
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * rad) * math.cos(lat2 * rad) * math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadius * math.asin(math.sqrt(h));
}

/// Somme des distances de haversine entre points consécutifs.
double trackLength(List<(double, double)> pts) {
  var d = 0.0;
  for (var i = 1; i < pts.length; i++) {
    d += haversine(pts[i - 1].$1, pts[i - 1].$2, pts[i].$1, pts[i].$2);
  }
  return d;
}

/// Dénivelé positif : somme brute des montées, et avec une hystérésis de [threshold] mètres.
(double raw, double hysteresis) elevationGain(List<double> ele, {double threshold = 3}) {
  var raw = 0.0, hyst = 0.0;
  var ref = ele.first;
  for (var i = 1; i < ele.length; i++) {
    if (ele[i] > ele[i - 1]) raw += ele[i] - ele[i - 1];
    if (ele[i] - ref >= threshold) {
      hyst += ele[i] - ref;
      ref = ele[i];
    } else if (ref - ele[i] >= threshold) {
      ref = ele[i];
    }
  }
  return (raw, hyst);
}
