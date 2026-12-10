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

/// Longueur du segment, en mètres, qui donne sa direction à chaque extrémité (ligne de départ
/// et ligne d'arrivée perpendiculaires à cette direction) : assez pour lisser le bruit GPS.
const double crossingDirectionLength = 20;

/// Un pas du tracé franchit franchement la ligne s'il avance dans le sens du segment d'au
/// moins ce cosinus de sa longueur (15° d'écart au plus). Plus oblique, l'erreur du bruit GPS
/// sur l'instant croît en 1 / cos θ : le tracé rejoint (ou quitte) le segment de côté.
/// Banc de S5 (1 000 tirages du bruit des courses B et C) : 15°, 30° et le passage au plus
/// près seul sont à égalité (erreur moyenne 0,75 à 0,88 s, plancher du bruit) ; 60° est un
/// peu moins bon.
const double crossingMinCosine = 0.966;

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

/// Un franchissement de la ligne de départ ou d'arrivée, retenu pour une visite de sa zone.
class _Visit {
  _Visit(this.isStart, this.segment, this.time, this.nearestPoint);

  final bool isStart;

  /// Indice k du segment du tracé (points k → k + 1) qui franchit la ligne.
  final int segment;

  /// Instant du franchissement, interpolé, en secondes depuis le premier point.
  final double time;

  /// Point du tracé le plus proche du franchissement (k ou k + 1).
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
  final path = [for (final (lat, lon) in s.path) (plane.x(lon), plane.y(lat))];
  final (ex, ey) = path.last;
  final (sx, sy) = _direction(path, fromStart: true);
  final (fx, fy) = _direction(path, fromStart: false);
  final events = [
    ...track.visits(0, 0, sx, sy, isStart: true, slow: a.sport.autoPauseSpeed),
    ...track.visits(ex, ey, fx, fy, isStart: false, slow: a.sport.autoPauseSpeed),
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

/// Direction unitaire du segment à son départ ([fromStart]) ou à son arrivée : de l'extrémité
/// au point du tracé situé à [crossingDirectionLength] le long du segment (ou l'inverse à
/// l'arrivée), toujours dans le sens du segment. (1, 0) si le segment n'a pas de longueur.
(double, double) _direction(List<(double, double)> path, {required bool fromStart}) {
  final pts = fromStart ? path : path.reversed.toList();
  final (ox, oy) = pts.first;
  var walked = 0.0;
  var (tx, ty) = pts.last;
  for (var i = 1; i < pts.length; i++) {
    final (ax, ay) = pts[i - 1];
    final (bx, by) = pts[i];
    final len = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
    if (walked + len >= crossingDirectionLength && len > 0) {
      final u = (crossingDirectionLength - walked) / len;
      (tx, ty) = (ax + u * (bx - ax), ay + u * (by - ay));
      break;
    }
    walked += len;
  }
  var (dx, dy) = (tx - ox, ty - oy);
  if (!fromStart) (dx, dy) = (-dx, -dy);
  final norm = math.sqrt(dx * dx + dy * dy);
  return norm > 0 ? (dx / norm, dy / norm) : (1.0, 0.0);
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

  /// Passages à l'extrémité (px, py) du segment, de direction unitaire (dx, dy) : un par
  /// visite de la zone de rayon `segmentEndpointTolerance` (suite maximale de segments du
  /// tracé qui y entrent). [slow] : vitesse (m/s) sous laquelle un segment du tracé est un arrêt.
  ///
  /// 1. Franchissement de la ligne perpendiculaire au segment, dans le sens du segment, à moins
  ///    de 25 m de l'extrémité, par un pas du tracé franc (à moins de 15° de la direction, et
  ///    plus rapide que [slow] : le bruit d'un arrêt sur la ligne ne la franchit pas) ;
  ///    instant interpolé entre les deux points qui l'encadrent. Au départ, le dernier de la
  ///    visite (on attend au feu, puis on part) ; à l'arrivée, le premier (une photo au sommet
  ///    ne compte pas).
  /// 2. Sinon (tracé qui rejoint le segment de côté, ou le quitte avant la ligne) : passage au
  ///    plus près de l'extrémité, interpolé, cherché seulement dans la partie en mouvement de
  ///    la visite (après son dernier arrêt au départ, avant son premier arrêt à l'arrivée).
  List<_Visit> visits(
    double px,
    double py,
    double dx,
    double dy, {
    required bool isStart,
    required double slow,
  }) {
    const r2 = segmentEndpointTolerance * segmentEndpointTolerance;
    final n = xs.length;
    final along = Float64List(n);
    for (var i = 0; i < n; i++) {
      along[i] = (xs[i] - px) * dx + (ys[i] - py) * dy;
    }
    final out = <_Visit>[];
    var first = -1;
    for (var k = 0; k + 1 <= n; k++) {
      final inside = k + 1 < n && _project(k, px, py).$1 < r2;
      if (inside && first < 0) first = k;
      if (inside || first < 0) continue;
      final v =
          _crossing(first, k - 1, along, px, py, isStart, slow) ??
          _nearest(first, k - 1, px, py, isStart, slow);
      if (v != null) out.add(v);
      first = -1;
    }
    return out;
  }

  _Visit? _crossing(
    int from,
    int to,
    Float64List along,
    double px,
    double py,
    bool isStart,
    double slow,
  ) {
    const r2 = segmentEndpointTolerance * segmentEndpointTolerance;
    _Visit? chosen;
    for (var k = from; k <= to; k++) {
      final a = along[k], b = along[k + 1];
      if (!(a <= 0 && b >= 0 && b > a)) continue;
      final sx = xs[k + 1] - xs[k], sy = ys[k + 1] - ys[k];
      final step = math.sqrt(sx * sx + sy * sy);
      if (b - a < crossingMinCosine * step || step < slow * (ts[k + 1] - ts[k])) continue;
      final u = -a / (b - a);
      final cx = xs[k] + u * sx - px, cy = ys[k] + u * sy - py;
      if (cx * cx + cy * cy > r2) continue;
      chosen = _Visit(isStart, k, ts[k] + u * (ts[k + 1] - ts[k]), u < 0.5 ? k : k + 1);
      if (!isStart) break;
    }
    return chosen;
  }

  _Visit? _nearest(int from, int to, double px, double py, bool isStart, double slow) {
    bool stopped(int k) {
      final dt = ts[k + 1] - ts[k];
      final sx = xs[k + 1] - xs[k], sy = ys[k + 1] - ys[k];
      return dt <= 0 || math.sqrt(sx * sx + sy * sy) < slow * dt;
    }

    var lo = from, hi = to;
    if (isStart) {
      for (var k = to; k >= from; k--) {
        if (stopped(k)) {
          lo = k + 1;
          break;
        }
      }
    } else {
      for (var k = from; k <= to; k++) {
        if (stopped(k)) {
          hi = k - 1;
          break;
        }
      }
    }
    var bestD = double.infinity, bestK = -1, bestU = 0.0;
    for (var k = lo; k <= hi; k++) {
      final (d2, u) = _project(k, px, py);
      if (d2 < bestD) {
        (bestD, bestK, bestU) = (d2, k, u);
      }
    }
    if (bestK < 0) return null;
    final time = ts[bestK] + bestU * (ts[bestK + 1] - ts[bestK]);
    return _Visit(isStart, bestK, time, bestU < 0.5 ? bestK : bestK + 1);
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
