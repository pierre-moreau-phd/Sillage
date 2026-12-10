/// Statistiques en direct pendant l'enregistrement.
library;

import 'dart:collection';

import 'models.dart';
import 'sport.dart';
import 'src/track_accumulator.dart';
import 'src/track_filter.dart';

/// État affiché pendant l'enregistrement, à un instant donné.
class LiveSnapshot {
  /// Crée un état.
  const LiveSnapshot({
    required this.distance,
    required this.moving,
    required this.elapsed,
    required this.speed,
    this.elevationGain,
    required this.autoPaused,
    this.lastPoint,
    required this.pointCount,
  });

  /// État avant le premier point : tout à zéro.
  static const empty = LiveSnapshot(
    distance: 0,
    moving: 0,
    elapsed: 0,
    speed: 0,
    autoPaused: false,
    pointCount: 0,
  );

  /// Distance parcourue, en mètres (mêmes règles que `computeStats`).
  final double distance;

  /// Temps de déplacement en secondes : hors pauses manuelles et pause automatique.
  final double moving;

  /// Temps écoulé en secondes, du premier point gardé au dernier événement (point, pause ou
  /// reprise). L'horloge affichée entre deux points reste à la charge de l'enregistreur.
  final double elapsed;

  /// Vitesse actuelle en m/s, lissée sur `speedWindowSeconds` (10 s) ; 0 à l'arrêt.
  final double speed;

  /// Dénivelé positif en mètres (hystérésis de 3 m) ; null tant qu'aucun point n'a d'altitude.
  final double? elevationGain;

  /// Vrai si la pause automatique est en cours.
  final bool autoPaused;

  /// Dernier point gardé (après filtrage) ; null avant le premier.
  final TrackPoint? lastPoint;

  /// Nombre de points gardés.
  final int pointCount;

  /// Allure actuelle en secondes par kilomètre (1000 / [speed]) ; null si [speed] est nulle.
  double? get pace => speed > 0 ? 1000 / speed : null;

  @override
  bool operator ==(Object other) =>
      other is LiveSnapshot &&
      other.distance == distance &&
      other.moving == moving &&
      other.elapsed == elapsed &&
      other.speed == speed &&
      other.elevationGain == elevationGain &&
      other.autoPaused == autoPaused &&
      other.lastPoint == lastPoint &&
      other.pointCount == pointCount;

  @override
  int get hashCode => Object.hash(
    distance,
    moving,
    elapsed,
    speed,
    elevationGain,
    autoPaused,
    lastPoint,
    pointCount,
  );
}

/// Calcule les statistiques au fil des points reçus pendant l'enregistrement.
///
/// Rejouer les mêmes appels (points, pauses, reprises) redonne le même état : c'est ainsi que
/// l'enregistreur reconstruit une sortie interrompue à partir de son journal.
///
/// Chaque appel coûte O(1) amorti. Les calculs sont ceux de `computeStats` (même code) :
/// `computeStats` sur [points] et [pauses] redonne la même distance, le même temps de
/// déplacement et le même dénivelé.
class LiveTracker {
  /// Crée un suivi pour [sport] ; [autoPause] active la pause automatique.
  LiveTracker(this.sport, {this.autoPause = true})
    : _acc = TrackAccumulator(sport, autoPause: autoPause),
      _filter = PointFilter(sport);

  /// Sport enregistré (seuils de filtrage et de pause automatique).
  final Sport sport;

  /// Vrai si la pause automatique est active.
  final bool autoPause;

  TrackAccumulator _acc;
  final PointFilter _filter;
  final List<TimeRange> _pauses = [];
  DateTime? _pausedAt;
  DateTime? _resumedAt;
  bool _afterPause = false;
  DateTime? _lastEvent;

  /// Ajoute un point brut. Le suivi filtre lui-même, avec les règles de `cleanTrack`
  /// (précision > 25 m, saut impossible, doublon de temps, recalage après un trou). Un point
  /// reçu pendant une pause manuelle est ignoré, de même qu'un point daté d'avant la dernière
  /// reprise. Le premier point après une reprise n'est pas comparé au dernier d'avant la pause
  /// (saut permis). Un trou du filtre devient une pause de [pauses] (du dernier point gardé au
  /// premier d'après) ; un premier morceau contredit par la suite est oublié.
  void add(TrackPoint p) {
    if (_pausedAt != null) return;
    final resumed = _resumedAt;
    if (resumed != null && p.time.isBefore(resumed)) return;
    final step = _filter.accept(p);
    if (step.added.isEmpty) return;
    if (step.dropFirstRun) _acc = TrackAccumulator(sport, autoPause: autoPause);
    final gap = step.breakBefore && _acc.points.isNotEmpty;
    if (gap) _pauses.add(TimeRange(_acc.points.last.time, step.added.first.time));
    var afterPause = gap || (_afterPause && _acc.points.isNotEmpty);
    for (final q in step.added) {
      _acc.add(q, afterPause: afterPause);
      afterPause = false;
    }
    _afterPause = false;
    _touch(step.added.last.time);
  }

  /// Commence une pause manuelle à l'instant [at] (UTC). Sans effet si une pause est en cours.
  /// Une pause datée d'avant le dernier point commence à ce point.
  void pause(DateTime at) {
    if (_pausedAt != null) return;
    final last = _acc.points.isEmpty ? null : _acc.points.last.time;
    final start = last != null && at.isBefore(last) ? last : at;
    _pausedAt = start.toUtc();
    _touch(start);
  }

  /// Termine la pause manuelle en cours à l'instant [at] (UTC). Sans effet hors pause ; une
  /// pause de durée nulle n'est pas gardée.
  void resume(DateTime at) {
    final start = _pausedAt;
    if (start == null) return;
    _pausedAt = null;
    if (!at.isAfter(start)) return;
    final end = at.toUtc();
    _pauses.add(TimeRange(start, end));
    _resumedAt = end;
    _afterPause = true;
    _filter.forgetReference();
    _touch(end);
  }

  void _touch(DateTime t) {
    final last = _lastEvent;
    if (last == null || t.isAfter(last)) _lastEvent = t;
  }

  /// État actuel.
  LiveSnapshot get snapshot {
    if (_acc.points.isEmpty) return LiveSnapshot.empty;
    final first = _acc.points.first.time;
    final last = _lastEvent ?? first;
    final paused = _pausedAt != null;
    final autoPaused = !paused && _acc.inAutoPause;
    return LiveSnapshot(
      distance: _acc.distance,
      moving: _acc.moving < 0 ? 0 : _acc.moving,
      elapsed: last.isAfter(first) ? secondsBetween(first, last) : 0,
      speed: paused || autoPaused ? 0 : _acc.speed.last,
      elevationGain: _acc.gain,
      autoPaused: autoPaused,
      lastPoint: _acc.points.last,
      pointCount: _acc.points.length,
    );
  }

  /// Points gardés, dans l'ordre : ce sont les `points` de l'activité à la fin.
  /// Vue non modifiable, sans copie.
  List<TrackPoint> get points => UnmodifiableListView(_acc.points);

  /// Pauses terminées, dans l'ordre : pauses manuelles et trous du filtre (voir [add]). Une
  /// pause en cours n'y figure pas : pour finir une sortie en pause, l'enregistreur appelle
  /// d'abord [resume].
  List<TimeRange> get pauses => UnmodifiableListView(_pauses);
}
