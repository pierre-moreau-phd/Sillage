/// Calcul complet des statistiques d'une activité (corps de `computeStats`).
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import 'dart:math' as math;

import '../models.dart';
import '../records.dart' show bestEffortTargets;
import '../stats.dart';
import 'track_accumulator.dart';
import 'track_filter.dart';

/// Statistiques de [a] (voir `computeStats`).
ActivityStats computeActivityStats(Activity a, {required bool autoPause}) {
  final acc = TrackAccumulator(
    a.sport,
    autoPause: autoPause,
    leadSeconds: a.watch?.leadSeconds ?? 0,
  );
  final breaks = pauseBreaks(a.points, a.pauses);
  for (var i = 0; i < a.points.length; i++) {
    acc.add(a.points[i], afterPause: breaks[i]);
  }
  final n = acc.points.length;
  if (n == 0) {
    return const ActivityStats(distance: 0, elapsed: 0, moving: 0, avgSpeed: 0, maxSpeed: 0);
  }
  final cumMoving = List<double>.filled(n, acc.leadMoving);
  for (var i = 1; i < n; i++) {
    cumMoving[i] = cumMoving[i - 1] + (acc.autoPaused[i] ? 0 : acc.segDt[i]);
  }
  final distance = acc.distance;
  final moving = math.max(0.0, cumMoving.last);
  var hrSum = 0, hrCount = 0, hrMax = 0;
  for (final p in acc.points) {
    final hr = p.hr;
    if (hr == null || hr <= 0) continue;
    hrSum += hr;
    hrCount++;
    if (hr > hrMax) hrMax = hr;
  }
  final eles = filledElevations(acc.smoothEle);
  // Départ avant le signal GPS : les cumuls commencent à (0 m, 0 s), pas au premier point.
  final lead = acc.clock.first > 0 || acc.cumDist.first > 0;
  List<T> fromStart<T>(T zero, List<T> values) => lead ? [zero, ...values] : values;
  final cumDist = fromStart(0.0, acc.cumDist);
  return ActivityStats(
    distance: distance,
    elapsed: acc.clock.last,
    moving: moving,
    avgSpeed: moving > 0 ? distance / moving : 0,
    maxSpeed: acc.maxSpeed,
    elevationGain: a.watch?.ascent ?? acc.gain,
    elevationLoss: a.watch?.descent ?? acc.loss,
    avgHr: hrCount > 0 ? (hrSum / hrCount).round() : null,
    maxHr: hrCount > 0 ? hrMax : null,
    splits: kilometerSplits(
      cumDist,
      fromStart(0.0, cumMoving),
      eles == null ? null : fromStart(eles.first, eles),
      known: fromStart(null, acc.smoothEle),
    ),
    bestEfforts: bestEfforts(cumDist, fromStart(0.0, acc.clock), bestEffortTargets(a.sport)),
    elevationProfile: eles == null ? const [] : _elevationProfile(acc),
    speedProfile: resample(acc.cumDist, acc.speed),
  );
}

List<(double, double)> _elevationProfile(TrackAccumulator acc) {
  final xs = <double>[], ys = <double>[];
  for (var i = 0; i < acc.points.length; i++) {
    final e = acc.smoothEle[i];
    if (e == null) continue;
    xs.add(acc.cumDist[i]);
    ys.add(e);
  }
  return resample(xs, ys);
}

/// Altitudes lissées sans trou : un point sans altitude prend la dernière connue (la première
/// connue en tête). Null si aucun point n'a d'altitude.
List<double>? filledElevations(List<double?> smooth) {
  final first = smooth.firstWhere((e) => e != null, orElse: () => null);
  if (first == null) return null;
  var last = first;
  return [for (final e in smooth) last = e ?? last];
}

/// Découpage par kilomètre : passage de chaque kilomètre interpolé dans le segment qui le
/// franchit ; temps de déplacement d'après [cumMoving] ; dernier partiel s'il fait au moins 1 m.
///
/// [known] : altitudes mesurées (null = absente). Un kilomètre sans altitude mesurée après son
/// début a un dénivelé inconnu (null), pas 0 tiré des altitudes recopiées (relecture S4 4.2).
List<Split> kilometerSplits(
  List<double> cumDist,
  List<double> cumMoving,
  List<double>? eles, {
  List<double?>? known,
}) {
  final total = cumDist.last;
  final splits = <Split>[];
  var prevTime = 0.0;
  double? prevEle = eles?.first;
  var idx = 1, from = 0;
  bool measured(int to) {
    if (known == null) return true;
    for (var k = from + 1; k <= to && k < known.length; k++) {
      if (known[k] != null) return true;
    }
    return false;
  }

  for (var km = 1; km * 1000.0 <= total; km++) {
    final target = km * 1000.0;
    while (cumDist[idx] < target) {
      idx++;
    }
    final d0 = cumDist[idx - 1], d1 = cumDist[idx];
    final f = d1 > d0 ? (target - d0) / (d1 - d0) : 1.0;
    final time = cumMoving[idx - 1] + f * (cumMoving[idx] - cumMoving[idx - 1]);
    final ele = eles == null ? null : eles[idx - 1] + f * (eles[idx] - eles[idx - 1]);
    splits.add(
      Split(
        index: km,
        meters: 1000,
        seconds: time - prevTime,
        eleDelta: ele == null || prevEle == null || !measured(idx) ? null : ele - prevEle,
      ),
    );
    prevTime = time;
    prevEle = ele;
    from = idx;
  }
  final rest = total - splits.length * 1000.0;
  if (rest >= 1) {
    final lastEle = eles?.last;
    splits.add(
      Split(
        index: splits.length + 1,
        meters: rest,
        seconds: cumMoving.last - prevTime,
        eleDelta: lastEle == null || prevEle == null || !measured(cumDist.length - 1)
            ? null
            : lastEle - prevEle,
      ),
    );
  }
  return splits;
}

/// Meilleur temps (d'après [clock], temps écoulé) pour chaque distance de [targets] atteinte.
///
/// Le temps en fonction de la distance est linéaire par morceaux : son minimum sur une fenêtre
/// de longueur fixe est atteint quand une extrémité tombe sur un point. On essaie donc les
/// fenêtres qui finissent sur un point (départ interpolé) et celles qui y commencent (arrivée
/// interpolée), chacune en un seul passage à deux indices : O(n) par cible.
Map<int, double> bestEfforts(List<double> cumDist, List<double> clock, List<int> targets) {
  final n = cumDist.length;
  final total = cumDist.last;
  final out = <int, double>{};
  for (final target in targets) {
    if (target > total) continue;
    var best = double.infinity;
    var j = 0;
    for (var i = 0; i < n; i++) {
      final s = cumDist[i] - target;
      if (s < 0) continue;
      while (j + 1 < n && cumDist[j + 1] <= s) {
        j++;
      }
      best = math.min(best, clock[i] - _timeAt(cumDist, clock, j, s));
    }
    var e = 0;
    for (var k = 0; k < n; k++) {
      final end = cumDist[k] + target;
      if (end > total) break;
      while (cumDist[e] < end) {
        e++;
      }
      final te = e == 0 ? clock[0] : _timeAt(cumDist, clock, e - 1, end);
      best = math.min(best, te - clock[k]);
    }
    if (best.isFinite) out[target] = best;
  }
  return out;
}

/// Instant interpolé où la distance [d] est atteinte, entre les points [j] et j + 1.
double _timeAt(List<double> cumDist, List<double> clock, int j, double d) {
  if (j + 1 >= cumDist.length) return clock[j];
  final d0 = cumDist[j], d1 = cumDist[j + 1];
  if (d1 <= d0) return clock[j];
  return clock[j] + (d - d0) / (d1 - d0) * (clock[j + 1] - clock[j]);
}

/// Au plus [maxPoints] couples (x, y), à x régulièrement espacés et y interpolé ; tous les
/// couples s'il y en a assez peu. Sur une étendue nulle, échantillonne par rang.
List<(double, double)> resample(
  List<double> xs,
  List<double> ys, [
  int maxPoints = maxProfilePoints,
]) {
  final n = xs.length;
  if (n <= maxPoints) return [for (var i = 0; i < n; i++) (xs[i], ys[i])];
  final x0 = xs.first, x1 = xs.last;
  if (!(x1 > x0)) {
    return [
      for (var k = 0; k < maxPoints; k++)
        (xs[k * (n - 1) ~/ (maxPoints - 1)], ys[k * (n - 1) ~/ (maxPoints - 1)]),
    ];
  }
  final out = <(double, double)>[];
  var i = 1;
  for (var k = 0; k < maxPoints; k++) {
    final x = k == maxPoints - 1 ? x1 : x0 + (x1 - x0) * k / (maxPoints - 1);
    while (i < n - 1 && xs[i] < x) {
      i++;
    }
    final a = xs[i - 1], b = xs[i];
    final f = b > a ? ((x - a) / (b - a)).clamp(0.0, 1.0) : 1.0;
    out.add((x, ys[i - 1] + f * (ys[i] - ys[i - 1])));
  }
  return out;
}
