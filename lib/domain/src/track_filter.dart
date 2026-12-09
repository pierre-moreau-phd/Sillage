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

/// Nombre de points refusés mais cohérents entre eux (plausibles l'un après l'autre pour le
/// sport) qui font repartir le filtre : c'était le point de référence qui était faux, ou l'on
/// s'est déplacé pendant un trou (voiture, train).
const int reanchorPoints = 5;

/// Trou, en secondes, au-delà duquel un saut impossible fait repartir le filtre aussitôt (deux
/// parties d'un tracé séparées par un trajet sans GPS).
const double gapSeconds = 60;

/// Ce que devient un point présenté à [PointFilter.accept].
class FilterStep {
  const FilterStep._(this.added, {this.breakBefore = false, this.dropFirstRun = false});

  /// Point refusé (ou mis en attente) : rien à ajouter.
  static const FilterStep rejected = FilterStep._([]);

  /// Points à ajouter au tracé, dans l'ordre ; vide si le point est refusé ou en attente.
  final List<TrackPoint> added;

  /// Vrai si un trou sépare le dernier point gardé du premier de [added] : il compte comme une
  /// pause (ni distance ni temps de déplacement).
  final bool breakBefore;

  /// Vrai si les points gardés jusqu'ici (un premier morceau de moins de [reanchorPoints]
  /// points, contredit par la suite) sont à retirer avant d'ajouter [added].
  final bool dropFirstRun;
}

/// Filtre incrémental : on lui présente les points dans l'ordre du temps.
///
/// Refuse un point aux coordonnées impossibles ou nulles (0, 0), de précision > [maxAccuracy],
/// pas plus récent que le dernier point gardé (doublon de temps : le premier gardé reste), ou
/// trop loin du dernier point gardé pour `Sport.maxPlausibleSpeed`. Se recale (S5) :
/// - un saut impossible après plus de [gapSeconds] sans point repart du nouveau point ;
/// - [reanchorPoints] points refusés mais plausibles l'un après l'autre repartent du premier
///   d'entre eux ;
/// dans les deux cas, le trou compte comme une pause (`FilterStep.breakBefore`). Un premier
/// morceau plus court que [reanchorPoints] ainsi contredit (premier point aberrant) est retiré.
class PointFilter {
  /// Crée un filtre pour [sport].
  PointFilter(this.sport);

  /// Sport (vitesse plausible maximale).
  final Sport sport;

  TrackPoint? _reference;
  bool _fresh = false;
  bool _firstRun = true;
  int _kept = 0;
  final List<TrackPoint> _pending = [];

  bool _plausible(TrackPoint from, TrackPoint to) =>
      pointDistance(from, to) <= sport.maxPlausibleSpeed * secondsBetween(from.time, to.time);

  /// Décide du sort de [p] (voir [FilterStep]).
  FilterStep accept(TrackPoint p) {
    if (!validCoordinates(p.lat, p.lon) || isNullIsland(p.lat, p.lon)) {
      return FilterStep.rejected;
    }
    final accuracy = p.accuracy;
    if (accuracy != null && !(accuracy <= maxAccuracy)) return FilterStep.rejected;
    final ref = _reference;
    if (ref != null && !p.time.isAfter(ref.time)) return FilterStep.rejected;
    if (ref == null || _fresh) return _keep([p]);
    if (_plausible(ref, p)) {
      _pending.clear();
      return _keep([p]);
    }
    final last = _pending.lastOrNull;
    if (last == null || !p.time.isAfter(last.time) || !_plausible(last, p)) _pending.clear();
    _pending.add(p);
    final enough = _pending.length >= reanchorPoints;
    if (!enough && secondsBetween(ref.time, _pending.first.time) <= gapSeconds) {
      return FilterStep.rejected;
    }
    final run = List<TrackPoint>.of(_pending);
    _pending.clear();
    return _keep(run, gap: true, contradicted: enough);
  }

  FilterStep _keep(List<TrackPoint> points, {bool gap = false, bool contradicted = false}) {
    final drop = contradicted && _firstRun && _kept < reanchorPoints;
    if (gap && !drop) _firstRun = false;
    _kept = drop || gap ? points.length : _kept + points.length;
    _reference = points.last;
    _fresh = false;
    return FilterStep._(points, breakBefore: gap && !drop, dropFirstRun: drop);
  }

  /// Oublie la référence des sauts (après une pause manuelle : on a pu se déplacer) ; le
  /// prochain point est gardé sans comparaison au dernier.
  void forgetReference() {
    if (_reference == null) return;
    _fresh = true;
    _firstRun = false;
    _pending.clear();
  }
}

/// Vrai si ([lat], [lon]) est le point (0, 0) : position par défaut d'un récepteur sans
/// position (FIT à zéro, GPX mal exporté), jamais une vraie sortie (golfe de Guinée).
bool isNullIsland(double lat, double lon) => lat.abs() < 1e-7 && lon.abs() < 1e-7;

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

/// Nettoyage complet (voir `cleanTrack`) : points gardés, et pauses = [pauses] (celles du
/// fichier, par exemple l'arrêt du chrono d'un FIT) plus les trous du filtre, dans l'ordre.
/// Après chaque pause de [pauses], le filtre oublie sa référence (déplacement permis).
({List<TrackPoint> points, List<TimeRange> pauses}) cleanWithGaps(
  List<TrackPoint> raw,
  Sport sport, {
  List<TimeRange> pauses = const [],
}) {
  final filter = PointFilter(sport);
  final sortedPauses = [...pauses]..sort((a, b) => a.start.compareTo(b.start));
  final points = <TrackPoint>[];
  final gaps = <TimeRange>[];
  var k = 0;
  for (final p in sortedByTime(raw)) {
    var crossed = false;
    while (k < sortedPauses.length && sortedPauses[k].start.isBefore(p.time)) {
      crossed = true;
      k++;
    }
    if (crossed) filter.forgetReference();
    final step = filter.accept(p);
    if (step.added.isEmpty) continue;
    if (step.dropFirstRun) points.clear();
    if (step.breakBefore && points.isNotEmpty) {
      gaps.add(TimeRange(points.last.time, step.added.first.time));
    }
    points.addAll(step.added);
  }
  final all = gaps.isEmpty
      ? pauses
      : ([...pauses, ...gaps]..sort((a, b) => a.start.compareTo(b.start)));
  return (points: points, pauses: all);
}

/// Points nettoyés seuls (voir [cleanWithGaps]).
List<TrackPoint> cleanPoints(List<TrackPoint> raw, Sport sport) => cleanWithGaps(raw, sport).points;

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
