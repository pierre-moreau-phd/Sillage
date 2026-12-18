/// Calculs de l'analyse détaillée (corps de `computeInsights` et `speedBands`).
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import 'dart:math' as math;

import '../insights.dart';
import '../models.dart';
import '../sport.dart';
import '../stats.dart' show maxSpeedWindowSeconds;
import 'stats_compute.dart';
import 'track_accumulator.dart';
import 'track_filter.dart';

/// Demi-fenêtre (m) de la mesure de pente : 100 m en tout, pour que le bruit d'altitude (quelques
/// décimètres au baromètre, plus au GPS) ne fabrique pas de côtes.
const double _gradeHalfWindow = 50;

/// Pente maximale retenue (valeur absolue) : le domaine mesuré par Minetti va jusqu'à 0,45.
const double _maxGrade = 0.45;

/// Part minimale de points mesurés (altitude, cardio) pour un chiffre qui les suppose continus.
const double _minCoverage = 0.9;

/// Analyse de [a] (voir `computeInsights`).
ActivityInsights analyzeActivity(Activity a, {required bool autoPause}) {
  final acc = TrackAccumulator(
    a.sport,
    autoPause: autoPause,
    leadSeconds: a.watch?.leadSeconds ?? 0,
  );
  final breaks = pauseBreaks(a.points, a.pauses);
  for (var i = 0; i < a.points.length; i++) {
    acc.add(a.points[i], afterPause: breaks[i]);
  }
  final n = a.points.length;
  if (n == 0) return const ActivityInsights(speeds: [], seconds: []);
  // Temps et distance de déplacement cumulés : les arrêts n'y comptent pas ; ce que la montre a
  // compté avant le premier point GPS, si.
  final seconds = List<double>.filled(n, 0);
  final time = List<double>.filled(n, acc.leadMoving);
  final dist = List<double>.filled(n, acc.cumDist.first);
  for (var i = 1; i < n; i++) {
    final stopped = acc.autoPaused[i];
    seconds[i] = stopped ? 0 : acc.segDt[i];
    time[i] = time[i - 1] + seconds[i];
    dist[i] = dist[i - 1] + (stopped ? 0 : acc.segDist[i]);
  }
  final speeds = _speeds(time, dist, acc.autoPaused);
  final points = a.points;
  List<(double, double)> profile(int? Function(TrackPoint) of, {required bool smooth}) {
    final values = [for (final p in points) of(p)?.toDouble()];
    final used = smooth ? _means(time, values) : values;
    final xs = <double>[], ys = <double>[];
    for (var i = 0; i < n; i++) {
      if (used[i] case final v?) {
        xs.add(acc.cumDist[i]);
        ys.add(v);
      }
    }
    return xs.length < 2 ? const [] : resample(xs, ys);
  }

  final powers = [for (final p in points) ?p.power];
  final eles = acc.smoothEle.whereType<double>().toList();
  return ActivityInsights(
    speeds: speeds,
    seconds: seconds,
    speedRange: _range(speeds, seconds),
    hrProfile: profile((p) => p.hr, smooth: false),
    cadenceProfile: profile((p) => p.cadence, smooth: true),
    powerProfile: profile((p) => p.power, smooth: true),
    splitHr: _splitHr(points, acc.cumDist),
    avgCadence: meanCadence(points),
    maxCadence: _max([for (final p in points) ?p.cadence]),
    avgPower: _mean(powers)?.round(),
    maxPower: _max(powers),
    minElevation: eles.isEmpty ? null : eles.reduce(math.min),
    maxElevation: eles.isEmpty ? null : eles.reduce(math.max),
    flatSpeed: a.sport == Sport.run && eles.length >= _minCoverage * n
        ? _flatSpeed(acc, time.last, dist)
        : null,
    halves: _halves(time, dist),
    hrDrift: a.sport == Sport.run || a.sport == Sport.ride ? _drift(points, time, dist) : null,
  );
}

int? _max(List<int> values) => values.isEmpty ? null : values.reduce(math.max);

double? _mean(List<int> values) =>
    values.isEmpty ? null : values.fold(0, (s, v) => s + v) / values.length;

/// Cadence moyenne (voir `averageCadence`).
int? meanCadence(List<TrackPoint> points) => _mean([for (final p in points) ?p.cadence])?.round();

/// Bornes [from, to] de la fenêtre centrée sur chaque point, en temps de déplacement ; elle
/// contient toujours les deux points voisins (enregistrement espacé).
Iterable<(int, int, int)> _windows(List<double> time) sync* {
  const half = maxSpeedWindowSeconds / 2;
  final n = time.length;
  var from = 0, to = 0;
  for (var i = 0; i < n; i++) {
    while (time[i] - time[from] > half) {
      from++;
    }
    while (to + 1 < n && time[to + 1] - time[i] <= half) {
      to++;
    }
    yield (i, math.min(from, math.max(0, i - 1)), math.max(to, math.min(n - 1, i + 1)));
  }
}

List<double?> _speeds(List<double> time, List<double> dist, List<bool> stopped) {
  final out = List<double?>.filled(time.length, null);
  for (final (i, from, to) in _windows(time)) {
    final span = time[to] - time[from];
    if (!stopped[i] && span > 0) out[i] = (dist[to] - dist[from]) / span;
  }
  return out;
}

/// Moyenne des valeurs connues autour de chaque point ; un point sans valeur reste null.
List<double?> _means(List<double> time, List<double?> values) {
  final n = values.length;
  final sum = List<double>.filled(n + 1, 0), count = List<int>.filled(n + 1, 0);
  for (var i = 0; i < n; i++) {
    sum[i + 1] = sum[i] + (values[i] ?? 0);
    count[i + 1] = count[i] + (values[i] == null ? 0 : 1);
  }
  final out = List<double?>.filled(n, null);
  for (final (i, from, to) in _windows(time)) {
    if (values[i] != null) out[i] = (sum[to + 1] - sum[from]) / (count[to + 1] - count[from]);
  }
  return out;
}

/// Vitesse dépassée pendant la part 1 − [share] du temps ; [sorted] : (vitesse, secondes).
double _quantile(List<(double, double)> sorted, double share) {
  final total = sorted.fold(0.0, (s, e) => s + e.$2);
  var seen = 0.0;
  for (final (v, dt) in sorted) {
    seen += dt;
    if (seen >= share * total) return v;
  }
  return sorted.last.$1;
}

List<(double, double)> _weighted(List<double?> speeds, List<double> seconds) => [
  for (var i = 0; i < speeds.length; i++)
    if (speeds[i] case final v? when v > 0 && seconds[i] > 0) (v, seconds[i]),
]..sort((a, b) => a.$1.compareTo(b.$1));

(double, double)? _range(List<double?> speeds, List<double> seconds) {
  final sorted = _weighted(speeds, seconds);
  if (sorted.isEmpty) return null;
  final slow = _quantile(sorted, 0.05), fast = _quantile(sorted, 0.95);
  final spread = minSpeedSpread * _quantile(sorted, 0.5);
  if (fast - slow >= spread) return (slow, fast);
  final mid = (slow + fast) / 2;
  return (mid - spread / 2, mid + spread / 2);
}

List<int?> _splitHr(List<TrackPoint> points, List<double> cumDist) {
  if (!points.any((p) => p.hr != null)) return const [];
  final groups = List.generate((cumDist.last / 1000).floor() + 1, (_) => <int>[]);
  for (var i = 0; i < points.length; i++) {
    if (points[i].hr case final hr?) groups[(cumDist[i] / 1000).floor()].add(hr);
  }
  return [for (final g in groups) _mean(g)?.round()];
}

/// Coût énergétique de la course sur une pente [g] (J/kg/m), Minetti et al. 2002 ; 3,6 à plat.
double _runningCost(double g) =>
    ((((155.4 * g - 30.4) * g - 43.3) * g + 46.3) * g + 19.5) * g + 3.6;

double? _flatSpeed(TrackAccumulator acc, double moving, List<double> dist) {
  final eles = filledElevations(acc.smoothEle);
  if (eles == null || moving <= 0 || dist.last < 2 * _gradeHalfWindow) return null;
  final cum = acc.cumDist, n = cum.length;
  var from = 0, to = 0, flat = dist.first; // avant le signal GPS, pente inconnue : plat
  for (var i = 1; i < n; i++) {
    while (cum[i] - cum[from] > _gradeHalfWindow) {
      from++;
    }
    while (to + 1 < n && cum[to + 1] - cum[i] <= _gradeHalfWindow) {
      to++;
    }
    final (j, k) = (math.min(from, i - 1), math.max(to, i));
    final run = cum[k] - cum[j];
    final grade = run > 0 ? ((eles[k] - eles[j]) / run).clamp(-_maxGrade, _maxGrade) : 0.0;
    flat += (dist[i] - dist[i - 1]) * _runningCost(grade.toDouble()) / _runningCost(0);
  }
  return flat / moving;
}

/// Valeur de [ys] là où [xs] (croissant) atteint [x], interpolée ; avant le premier point, depuis
/// (0, 0).
double _at(List<double> xs, List<double> ys, double x) {
  if (x < xs.first) return ys.first * x / xs.first;
  var i = 1;
  while (i < xs.length - 1 && xs[i] < x) {
    i++;
  }
  final span = xs[i] - xs[i - 1];
  return span > 0 ? ys[i - 1] + (x - xs[i - 1]) / span * (ys[i] - ys[i - 1]) : ys[i];
}

(double, double)? _halves(List<double> time, List<double> dist) {
  final total = dist.last;
  if (total < halvesMinDistance) return null;
  final mid = _at(dist, time, total / 2), rest = time.last - mid;
  return mid > 0 && rest > 0 ? (total / 2 / mid, total / 2 / rest) : null;
}

double? _drift(List<TrackPoint> points, List<double> time, List<double> dist) {
  final total = time.last;
  if (total < driftMinSeconds) return null;
  final first = <int>[], second = <int>[];
  for (var i = 0; i < points.length; i++) {
    if (points[i].hr case final hr?) (time[i] <= total / 2 ? first : second).add(hr);
  }
  if (first.length + second.length < _minCoverage * points.length) return null;
  final hr1 = _mean(first), hr2 = _mean(second), half = _at(time, dist, total / 2);
  if (hr1 == null || hr2 == null || half <= 0) return null;
  final before = half / hr1, after = (dist.last - half) / hr2;
  return (before - after) / before;
}

/// Répartition du temps par tranche (voir `speedBands`).
List<SpeedBand> bandsOf(ActivityInsights i, {required bool pace}) {
  final values = [
    for (final (v, dt) in _weighted(i.speeds, i.seconds)) (pace ? 1000 / v : v * 3.6, dt),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  if (values.isEmpty) return const [];
  final lo = _quantile(values, 0.05), hi = _quantile(values, 0.95);
  final steps = pace ? const <num>[5, 10, 15, 20, 30, 60, 120, 300] : const <num>[0.5, 1, 2, 5, 10];
  int cell(double v, num step) => (v / step).floor();
  final step = steps
      .firstWhere((s) => cell(hi, s) - cell(lo, s) < 6, orElse: () => steps.last)
      .toDouble();
  final first = cell(lo, step), last = cell(hi, step);
  final inside = List<double>.filled(last - first + 1, 0);
  var under = 0.0, over = 0.0;
  for (final (v, dt) in values) {
    final c = cell(v, step);
    if (c < first) {
      under += dt;
    } else if (c > last) {
      over += dt;
    } else {
      inside[c - first] += dt;
    }
  }
  return [
    if (under > 0) SpeedBand(null, first * step, under),
    for (var k = 0; k < inside.length; k++)
      SpeedBand((first + k) * step, (first + k + 1) * step, inside[k]),
    if (over > 0) SpeedBand((last + 1) * step, null, over),
  ];
}
