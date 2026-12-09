// Doublures des fonctions du domaine pas encore écrites (lot S1) : volontairement simples,
// elles ne servent qu'à tester les couches données et enregistrement.

import 'dart:math';

import 'package:sillage/domain/domain.dart';

/// Haversine (même rayon que le domaine).
double fakeDistance(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371008.8;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
  final h = pow(sin(dLat / 2), 2) + cos(rad(lat1)) * cos(rad(lat2)) * pow(sin(dLon / 2), 2);
  return 2 * r * asin(sqrt(h));
}

/// Somme des distances entre points consécutifs.
double fakeLength(List<TrackPoint> p) {
  var d = 0.0;
  for (var i = 1; i < p.length; i++) {
    d += fakeDistance(p[i - 1].lat, p[i - 1].lon, p[i].lat, p[i].lon);
  }
  return d;
}

/// Doublure de `computeStats` : distance, temps, vitesse moyenne ; rien d'autre.
ActivityStats fakeStats(Activity a, {bool autoPause = true}) {
  final distance = fakeLength(a.points);
  final elapsed = a.points.last.time.difference(a.points.first.time).inMilliseconds / 1000;
  return ActivityStats(
    distance: distance,
    elapsed: elapsed,
    moving: autoPause ? elapsed : elapsed + 1,
    avgSpeed: elapsed > 0 ? distance / elapsed : 0,
    maxSpeed: 0,
    elevationGain: a.points.any((p) => p.ele != null) ? 1 : null,
    bestEfforts: {if (distance >= 1000) 1000: 300},
  );
}

/// Doublure de `findEfforts` : un passage par activité du même sport, sur tout le tracé.
List<SegmentEffort> fakeEfforts(Segment s, Activity a) => [
  if (s.sport == a.sport)
    SegmentEffort(
      segmentId: s.id,
      activityId: a.id,
      startIndex: 0,
      endIndex: a.points.length - 1,
      start: a.start,
      seconds: a.points.last.time.difference(a.start).inSeconds.toDouble(),
    ),
];

/// Doublure de `segmentFromActivity`.
Segment fakeSegment(Activity a, int startIndex, int endIndex, String name) {
  final part = a.points.sublist(startIndex, endIndex + 1);
  return Segment(
    id: newId(),
    name: name,
    sport: a.sport,
    path: [for (final p in part) (p.lat, p.lon)],
    length: fakeLength(part),
  );
}

/// Doublure de `LiveTracker` : filtre précision > 25 m et doublons de temps, ignore les points
/// en pause ; distance et temps de déplacement sans traverser les pauses.
class FakeTracker extends LiveTracker {
  /// Crée une doublure.
  FakeTracker(super.sport, {super.autoPause});

  final List<TrackPoint> _points = [];
  final List<TimeRange> _pauses = [];
  DateTime? _pausedAt;
  bool _gap = false;
  double _distance = 0, _moving = 0;
  DateTime? _last;

  @override
  void add(TrackPoint p) {
    if (_pausedAt != null) return;
    if ((p.accuracy ?? 0) > 25) return;
    final prev = _points.lastOrNull;
    if (prev != null && !p.time.isAfter(prev.time)) return;
    if (prev != null && !_gap) {
      _distance += fakeDistance(prev.lat, prev.lon, p.lat, p.lon);
      _moving += p.time.difference(prev.time).inMilliseconds / 1000;
    }
    _gap = false;
    _points.add(p);
    _last = p.time;
  }

  @override
  void pause(DateTime at) {
    _pausedAt ??= at;
    _last = at;
  }

  @override
  void resume(DateTime at) {
    final from = _pausedAt;
    if (from == null) return;
    _pauses.add(TimeRange(from, at));
    _pausedAt = null;
    _gap = true;
    _last = at;
  }

  @override
  LiveSnapshot get snapshot => LiveSnapshot(
    distance: _distance,
    moving: _moving,
    elapsed: _points.isEmpty ? 0 : _last!.difference(_points.first.time).inMilliseconds / 1000,
    speed: 3,
    elevationGain: _points.any((p) => p.ele != null) ? 0 : null,
    autoPaused: false,
    lastPoint: _points.lastOrNull,
    pointCount: _points.length,
  );

  @override
  List<TrackPoint> get points => List.unmodifiable(_points);

  @override
  List<TimeRange> get pauses => List.unmodifiable(_pauses);
}

/// Fabrique de [FakeTracker] (signature de `TrackerFactory`).
LiveTracker fakeTracker(Sport sport, {bool autoPause = true}) =>
    FakeTracker(sport, autoPause: autoPause);
