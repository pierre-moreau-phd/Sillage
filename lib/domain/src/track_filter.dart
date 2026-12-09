/// Règles d'acceptation d'un point GPS, communes à `cleanTrack` et à `LiveTracker`.
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import '../geo.dart';
import '../models.dart';
import '../sport.dart';
import '../stats.dart' show maxAccuracy;

/// Secondes entre deux instants (précision à la microseconde).
double secondsBetween(DateTime a, DateTime b) =>
    b.difference(a).inMicroseconds / Duration.microsecondsPerSecond;

/// Distance entre deux points, en mètres (haversine).
double pointDistance(TrackPoint a, TrackPoint b) => distanceMeters(a.lat, a.lon, b.lat, b.lon);

/// Filtre incrémental : on lui présente les points dans l'ordre du temps.
///
/// Refuse un point aux coordonnées impossibles, de précision > [maxAccuracy], pas plus récent
/// que le dernier point gardé (doublon de temps : le premier gardé reste), ou trop loin du
/// dernier point gardé pour `Sport.maxPlausibleSpeed`.
class PointFilter {
  /// Crée un filtre pour [sport].
  PointFilter(this.sport);

  /// Sport (vitesse plausible maximale).
  final Sport sport;

  TrackPoint? _reference;
  DateTime? _lastTime;

  /// Vrai si [p] est gardé ; il devient alors la référence des points suivants.
  bool accept(TrackPoint p) {
    if (!validCoordinates(p.lat, p.lon)) return false;
    final accuracy = p.accuracy;
    if (accuracy != null && !(accuracy <= maxAccuracy)) return false;
    final last = _lastTime;
    if (last != null && !p.time.isAfter(last)) return false;
    final ref = _reference;
    if (ref != null) {
      final dt = secondsBetween(ref.time, p.time);
      if (pointDistance(ref, p) > sport.maxPlausibleSpeed * dt) return false;
    }
    _reference = p;
    _lastTime = p.time;
    return true;
  }

  /// Oublie la référence des sauts (après une pause manuelle : on a pu se déplacer).
  void forgetReference() => _reference = null;
}

/// Vrai si ([lat], [lon]) sont des degrés WGS84 possibles.
bool validCoordinates(double lat, double lon) =>
    lat.isFinite && lon.isFinite && lat.abs() <= 90 && lon.abs() <= 180;

/// Points de [raw] dans l'ordre du temps ; à instant égal, l'ordre d'origine est gardé.
List<TrackPoint> sortedByTime(List<TrackPoint> raw) {
  var sorted = true;
  for (var i = 1; i < raw.length && sorted; i++) {
    if (raw[i].time.isBefore(raw[i - 1].time)) sorted = false;
  }
  if (sorted) return raw;
  final order = List<int>.generate(raw.length, (i) => i)
    ..sort((a, b) {
      final c = raw[a].time.compareTo(raw[b].time);
      return c != 0 ? c : a - b;
    });
  return [for (final i in order) raw[i]];
}

/// Nettoyage complet (voir `cleanTrack`).
List<TrackPoint> cleanPoints(List<TrackPoint> raw, Sport sport) {
  final filter = PointFilter(sport);
  return [
    for (final p in sortedByTime(raw))
      if (filter.accept(p)) p,
  ];
}

/// Pour chaque point i, vrai si une pause de [pauses] tombe entre les points i − 1 et i
/// (chevauche l'intervalle ouvert de leurs instants). Faux pour le premier point.
List<bool> pauseBreaks(List<TrackPoint> points, List<TimeRange> pauses) {
  final sorted = [...pauses]..sort((a, b) => a.start.compareTo(b.start));
  final out = List<bool>.filled(points.length, false);
  var k = 0;
  for (var i = 1; i < points.length; i++) {
    final prev = points[i - 1].time, t = points[i].time;
    while (k < sorted.length && !sorted[k].end.isAfter(prev)) {
      k++;
    }
    // Une pause plus longue peut chevaucher la suivante : on cherche parmi celles qui restent.
    for (var j = k; j < sorted.length && sorted[j].start.isBefore(t); j++) {
      if (sorted[j].end.isAfter(prev)) {
        out[i] = true;
        break;
      }
    }
  }
  return out;
}
