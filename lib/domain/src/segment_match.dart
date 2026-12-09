/// Recherche des passages d'une activité sur un segment (corps de `findEfforts`).
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../geo.dart';
import '../models.dart';
import '../segments.dart';
import 'track_filter.dart';

/// Espacement maximal des échantillons du segment pour la mesure de couverture, en mètres.
const double coverageStep = 5;

/// Nombre maximal de départs en attente d'une arrivée (activité qui tourne autour du départ).
const int maxPendingStarts = 8;

/// Projection plane locale (équirectangulaire) autour d'une origine : x vers l'est, y vers le
/// nord, en mètres. Erreur négligeable à l'échelle d'un segment.
class LocalPlane {
  /// Crée un plan d'origine ([lat0], [lon0]).
  LocalPlane(this.lat0, this.lon0)
    : kx = earthRadius * math.pi / 180 * math.cos(lat0 * math.pi / 180),
      ky = earthRadius * math.pi / 180;

  /// Latitude de l'origine.
  final double lat0;

  /// Longitude de l'origine.
  final double lon0;

  /// Mètres par degré de longitude et de latitude.
  final double kx, ky;

  /// Abscisse (m) d'une longitude.
  double x(double lon) => (lon - lon0) * kx;

  /// Ordonnée (m) d'une latitude.
  double y(double lat) => (lat - lat0) * ky;
}

/// Une visite d'une zone (départ ou arrivée) : meilleur segment du tracé et instant interpolé.
class _Visit {
  _Visit(this.isStart, this.segment, this.time, this.nearestPoint);

  final bool isStart;

  /// Indice k du segment du tracé (points k → k + 1) le plus proche du repère.
  final int segment;

  /// Instant du passage au plus près, en secondes depuis le premier point.
  final double time;

  /// Point du tracé le plus proche du repère.
  final int nearestPoint;
}

/// Passages de [a] sur [s] (voir `findEfforts`) ; [a] et [s] du même sport.
List<SegmentEffort> matchEfforts(Segment s, Activity a) {
  final pts = a.points;
  final n = pts.length;
  if (n < 2 || s.path.length < 2) return const [];
  final plane = LocalPlane(s.path.first.$1, s.path.first.$2);
  final xs = Float64List(n), ys = Float64List(n), ts = Float64List(n);
  for (var i = 0; i < n; i++) {
    xs[i] = plane.x(pts[i].lon);
    ys[i] = plane.y(pts[i].lat);
    ts[i] = secondsBetween(pts.first.time, pts[i].time);
  }
  final track = _Track(xs, ys, ts);
  final (ex, ey) = (plane.x(s.path.last.$2), plane.y(s.path.last.$1));
  final events = [
    ...track.visits(0, 0, isStart: true),
    ...track.visits(ex, ey, isStart: false),
  ]..sort((p, q) => p.time != q.time ? p.time.compareTo(q.time) : (p.isStart ? 1 : -1));
  final samples = _samples(s, plane);
  final efforts = <SegmentEffort>[];
  final pending = <_Visit>[];
  for (final e in events) {
    if (e.isStart) {
      pending.add(e);
      if (pending.length > maxPendingStarts) pending.removeAt(0);
      continue;
    }
    for (var k = pending.length - 1; k >= 0; k--) {
      final st = pending[k];
      if (st.time >= e.time || !track.covers(samples, st.segment, e.segment)) continue;
      final startTime = pts.first.time.add(Duration(microseconds: (st.time * 1e6).round()));
      efforts.add(
        SegmentEffort(
          segmentId: s.id,
          activityId: a.id,
          startIndex: st.nearestPoint,
          endIndex: e.nearestPoint,
          start: startTime,
          seconds: e.time - st.time,
        ),
      );
      pending.clear();
      break;
    }
  }
  return efforts;
}

/// Échantillons du segment, régulièrement espacés le long de son tracé (≤ [coverageStep]).
List<(double, double)> _samples(Segment s, LocalPlane plane) {
  final pts = [for (final (lat, lon) in s.path) (plane.x(lon), plane.y(lat))];
  final out = <(double, double)>[pts.first];
  for (var i = 1; i < pts.length; i++) {
    final (ax, ay) = pts[i - 1];
    final (bx, by) = pts[i];
    final len = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
    final steps = math.max(1, (len / coverageStep).ceil());
    for (var k = 1; k <= steps; k++) {
      out.add((ax + (bx - ax) * k / steps, ay + (by - ay) * k / steps));
    }
  }
  return out;
}

/// Tracé d'une activité dans le plan local.
class _Track {
  _Track(this.xs, this.ys, this.ts);

  final Float64List xs, ys, ts;

  /// Carré de la distance de (px, py) au segment k du tracé, et paramètre u ∈ [0, 1] du
  /// point le plus proche.
  (double, double) _project(int k, double px, double py) {
    final ax = xs[k], ay = ys[k];
    final dx = xs[k + 1] - ax, dy = ys[k + 1] - ay;
    final len2 = dx * dx + dy * dy;
    var u = len2 > 0 ? ((px - ax) * dx + (py - ay) * dy) / len2 : 0.0;
    u = u.clamp(0.0, 1.0);
    final qx = ax + u * dx - px, qy = ay + u * dy - py;
    return (qx * qx + qy * qy, u);
  }

  /// Visites de la zone de rayon `segmentEndpointTolerance` autour de (px, py) : suites
  /// maximales de segments du tracé qui y entrent.
  List<_Visit> visits(double px, double py, {required bool isStart}) {
    const r2 = segmentEndpointTolerance * segmentEndpointTolerance;
    final out = <_Visit>[];
    var bestD = double.infinity, bestK = -1, bestU = 0.0;
    void close() {
      if (bestK < 0) return;
      final time = ts[bestK] + bestU * (ts[bestK + 1] - ts[bestK]);
      final nearest = _dist2(bestK, px, py) <= _dist2(bestK + 1, px, py) ? bestK : bestK + 1;
      out.add(_Visit(isStart, bestK, time, _nearestAround(nearest, px, py)));
      bestD = double.infinity;
      bestK = -1;
    }

    for (var k = 0; k + 1 < xs.length; k++) {
      final (d2, u) = _project(k, px, py);
      if (d2 >= r2) {
        close();
      } else if (d2 < bestD) {
        bestD = d2;
        bestK = k;
        bestU = u;
      }
    }
    close();
    return out;
  }

  double _dist2(int i, double px, double py) =>
      (xs[i] - px) * (xs[i] - px) + (ys[i] - py) * (ys[i] - py);

  /// Point le plus proche de (px, py) en partant de [i] et en descendant la pente.
  int _nearestAround(int i, double px, double py) {
    var best = i;
    while (best > 0 && _dist2(best - 1, px, py) < _dist2(best, px, py)) {
      best--;
    }
    while (best + 1 < xs.length && _dist2(best + 1, px, py) < _dist2(best, px, py)) {
      best++;
    }
    return best;
  }

  /// Vrai si les segments [from] à [to] du tracé passent à moins de `segmentTrackTolerance`
  /// d'au moins `segmentMinCoverage` des [samples], dans l'ordre (sens du segment).
  bool covers(List<(double, double)> samples, int from, int to) {
    const r2 = segmentTrackTolerance * segmentTrackTolerance;
    final needed = (segmentMinCoverage * samples.length).ceil();
    var covered = 0, m = from;
    for (var i = 0; i < samples.length; i++) {
      final (px, py) = samples[i];
      for (var k = m; k <= to; k++) {
        if (_project(k, px, py).$1 <= r2) {
          covered++;
          m = k;
          break;
        }
      }
      if (covered + samples.length - 1 - i < needed) return false;
    }
    return covered >= needed;
  }
}
