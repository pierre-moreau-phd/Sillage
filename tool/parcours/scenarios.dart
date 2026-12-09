// Les sorties synthétiques générées par `tool/parcours.dart`, autour du bois de Vincennes.
//
// Tracés dessinés en mètres dans un plan local (x vers l'est, y vers le nord) dont l'origine
// est au milieu du bois ; ce sont des formes géométriques, pas les vrais chemins du bois.

import 'dart:math' as math;

import 'trace.dart';

/// Origine du plan local : bois de Vincennes (Paris 12e), lieu public.
const frame = LocalFrame(48.8340, 2.4400);

/// Altitude synthétique (m) d'un point du plan : collines douces entre 40 et 64 m. Elle ne
/// dépend que de la position, donc deux passages au même endroit ont la même altitude.
double altitudeAt(Xy p) =>
    52 +
    6 * math.sin(p.$1 / 650) +
    4 * math.cos(p.$2 / 420) +
    1.5 * math.sin((p.$1 + 2 * p.$2) / 230);

/// Une sortie à générer.
class Scenario {
  /// Crée une sortie.
  const Scenario({
    required this.file,
    required this.name,
    required this.sport,
    required this.gpxType,
    required this.start,
    required this.path,
    required this.speed,
    this.stops = const [],
    this.note = '',
    this.portionRange,
  });

  /// Nom du fichier dans `test/fixtures/`.
  final String file;

  /// Nom écrit dans le GPX (`trk/name`).
  final String name;

  /// Sport Sillage attendu (`run`, `ride`).
  final String sport;

  /// Valeur de `trk/type` dans le GPX.
  final String gpxType;

  /// Départ, en UTC.
  final DateTime start;

  /// Tracé sans bruit.
  final Polyline path;

  /// Vitesse (m/s) selon la distance parcourue (m).
  final double Function(double s) speed;

  /// Arrêts sur place.
  final List<Stop> stops;

  /// Remarque pour le README.
  final String note;

  /// Début et fin de la portion commune le long du tracé (m), pour les courses A, B, C.
  final (double, double)? portionRange;
}

/// La portion commune aux trois courses : un arc de 800 m exactement, d'ouest en est.
final Polyline portion = _portion();

Polyline _portion() {
  Polyline arc(double width) =>
      curve((u) => (-700 + width * u, 350 + 60 * math.sin(math.pi * u)), steps: 2000);
  return arc(_solve((w) => arc(w).length, 800, 600, 800));
}

/// Allures sur la portion commune (s/km) des courses A, B et C.
const portionPaces = {'A': 270.0, 'B': 315.0, 'C': 360.0};

/// Bissection : la valeur x de [lo, hi] telle que f(x) = target (f croissante).
double _solve(double Function(double) f, double target, double lo, double hi) {
  for (var i = 0; i < 80; i++) {
    final mid = (lo + hi) / 2;
    if (f(mid) < target) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return (lo + hi) / 2;
}

/// Vitesse de base [v] (m/s) modulée doucement le long du parcours.
double Function(double) _varying(double v, double amp, double wave) =>
    (s) =>
        v + amp * math.sin(2 * math.pi * s / wave) + amp / 3 * math.sin(2 * math.pi * s / 430 + 1);

Polyline _loop5k() {
  // Superellipse (exposant 2,6) mise à l'échelle pour faire exactement 5 000 m.
  Polyline shape(double k) => curve((u) {
    final a = 2 * math.pi * u;
    double pw(double c) => c.sign * math.pow(c.abs(), 2 / 2.6).toDouble();
    return (-300 + 1100 * k * pw(math.cos(a)), 650 * k * pw(math.sin(a)));
  });
  return shape(5000 / shape(1).length);
}

Polyline _out10k() {
  // Aller en vagues sur 3,7 km d'ouest en est ; amplitude ajustée pour faire 10 000 m.
  Polyline wave(double amp) =>
      curve((u) => (-1600 + 3700 * u, 100 + amp * math.sin(6 * math.pi * u)), steps: 6000);
  return wave(_solve((a) => wave(a).length, 10000, 0, 2000));
}

Scenario _portionRun(String id, int day, Xy from, Xy to) {
  final approach = line([from, portion.points.first]);
  final exit = line([portion.points.last, to]);
  final v = 1000 / portionPaces[id]!;
  final p0 = approach.length, p1 = p0 + portion.length;
  final elsewhere = _varying(v, 0.12, 900);
  return Scenario(
    file: 'course_portion_${id.toLowerCase()}.gpx',
    name: 'Course $id — portion commune',
    sport: 'run',
    gpxType: 'running',
    start: DateTime.utc(2026, 11, day, 8),
    path: approach.then(portion).then(exit),
    // Allure constante de 50 m avant la portion à 50 m après : temps théorique exact.
    speed: (s) => s >= p0 - 50 && s <= p1 + 50 ? v : elsewhere(s),
    note: 'Portion commune à allure constante ${_pace(portionPaces[id]!)}/km.',
    portionRange: (p0, p1),
  );
}

String _pace(double secondsPerKm) {
  final s = secondsPerKm.round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Toutes les sorties, dans l'ordre de génération (l'ordre fixe aussi la graine de chacune).
List<Scenario> scenarios() {
  final out10k = _out10k();
  return [
    Scenario(
      file: 'course_boucle_5km.gpx',
      name: 'Boucle du bois',
      sport: 'run',
      gpxType: 'running',
      start: DateTime.utc(2026, 11, 2, 7, 30),
      path: _loop5k(),
      speed: _varying(3.3, 0.15, 1700),
      stops: const [(at: 2600, seconds: 20)],
      note: 'Boucle fermée ; un arrêt de 20 s vers 2,6 km (pause automatique).',
    ),
    Scenario(
      file: 'velo_aller_retour_20km.gpx',
      name: 'Aller-retour à vélo',
      sport: 'ride',
      gpxType: 'cycling',
      start: DateTime.utc(2026, 11, 4, 13),
      path: out10k.then(out10k.reversed()),
      speed: _varying(7, 0.8, 3100),
      stops: const [(at: 10000, seconds: 60)],
      note: '10 km aller, demi-tour avec arrêt de 60 s, 10 km retour sur le même tracé.',
    ),
    _portionRun('A', 7, (-1500, -250), (700, 900)),
    _portionRun('B', 14, (-650, -750), (900, -300)),
    _portionRun('C', 21, (-1500, 900), (250, 1150)),
    Scenario(
      file: 'emulateur_1km.gpx',
      name: 'Parcours émulateur',
      sport: 'run',
      gpxType: 'running',
      start: DateTime.utc(2026, 12, 1, 9),
      path: line(const [(-1200, -450), (-700, -450), (-700, 50)]),
      speed: (_) => 1000 / 330,
      note: 'Pour `tool/rejouer_gpx.sh` : 500 m vers l\'est puis 500 m vers le nord, 5:30/km.',
    ),
  ];
}
