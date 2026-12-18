/// Cœur incrémental des statistiques, partagé par `computeStats` et `LiveTracker` : les deux
/// donnent donc exactement les mêmes distance, temps, vitesse et dénivelé sur les mêmes points.
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import 'dart:collection';
import 'dart:math' as math;

import '../models.dart';
import '../sport.dart';
import '../stats.dart'
    show autoPauseMinSeconds, elevationHysteresis, maxSpeedWindowSeconds, speedWindowSeconds;
import 'track_filter.dart';

/// Nombre d'altitudes de la moyenne glissante (lissage léger avant l'hystérésis).
const int elevationSmoothingPoints = 5;

/// Un segment plus rapide que ce multiple de `Sport.autoPauseSpeed` n'est jamais mis en pause
/// automatique (bords d'un arrêt : la seconde où l'on repart compte).
const double autoPauseMovingFactor = 2;

/// Accumule les points (déjà filtrés) d'une activité, un par un, en O(1) amorti.
///
/// Règles :
/// - distance : celle de la montre si le tracé la porte (`TrackPoint.odometer`, S7), avec les
///   mètres et les secondes d'avant le premier point GPS ; sinon haversine entre points
///   consécutifs, sauf à travers une pause manuelle ;
/// - pause automatique : au point i, fenêtre [j, i] où j est le dernier point (après la
///   dernière pause manuelle) d'au moins `autoPauseMinSeconds` (5 s) plus ancien ; si le
///   déplacement à vol d'oiseau de j à i divisé par la durée est sous `Sport.autoPauseSpeed`,
///   les segments de la fenêtre sont lents (sauf ceux plus rapides que
///   [autoPauseMovingFactor] × le seuil) ; une suite ininterrompue de segments lents sort du
///   temps de déplacement dès qu'elle dure au moins 5 s (un arrêt de 4 s compte) ;
/// - vitesse lissée : distance sur la fenêtre des 10 dernières secondes de temps actif (temps
///   écoulé moins les pauses manuelles) ;
/// - vitesse max : meilleure distance sur une fenêtre pleine de 30 s de temps actif (à défaut,
///   vitesse moyenne active) ;
/// - dénivelé : moyenne glissante des [elevationSmoothingPoints] dernières altitudes, puis
///   hystérésis de 3 m ; tout repart de zéro après une pause manuelle.
class TrackAccumulator {
  /// Crée un accumulateur pour [sport].
  TrackAccumulator(this.sport, {required this.autoPause, this.leadSeconds = 0});

  /// Sport (seuil de pause automatique).
  final Sport sport;

  /// Pause automatique active.
  final bool autoPause;

  /// Chrono de la montre avant le premier point GPS (`WatchData.leadSeconds`), en secondes.
  final double leadSeconds;

  /// Part de [leadSeconds] comptée en déplacement : tout, sauf si la montre y a mesuré moins que
  /// le seuil de pause automatique (attente du signal).
  double leadMoving = 0;

  /// Points reçus.
  final List<TrackPoint> points = [];

  /// Secondes depuis le premier point.
  final List<double> clock = [];

  /// Secondes de temps actif depuis le premier point (écarts des pauses manuelles retirés).
  final List<double> active = [];

  /// Distance cumulée, en mètres.
  final List<double> cumDist = [];

  /// Durée du segment qui finit au point i (0 au premier point et après une pause manuelle).
  final List<double> segDt = [];

  /// Longueur du segment qui finit au point i (0 au premier point et après une pause).
  final List<double> segDist = [];

  /// Vrai si le segment qui finit au point i est retiré par la pause automatique.
  final List<bool> autoPaused = [];

  /// Vitesse lissée au point i, en m/s.
  final List<double> speed = [];

  /// Altitude lissée au point i ; null si le point n'a pas d'altitude.
  final List<double?> smoothEle = [];

  /// Temps de déplacement, en secondes.
  double moving = 0;

  /// Dénivelé positif ; null tant qu'aucun point n'a d'altitude.
  double? gain;

  /// Dénivelé négatif (valeur positive) ; null tant qu'aucun point n'a d'altitude.
  double? loss;

  /// Vrai si le dernier segment est dans une pause automatique (suite lente d'au moins 5 s).
  bool get inAutoPause => _committed && _lastSlowSegment == points.length - 1;

  double _maxFull = 0;
  bool _anyFull = false;
  int _boundary = 0, _pauseStart = 0, _speedStart = 0, _maxStart = 0, _marked = 0;
  // Suite de segments lents en cours : segments pas encore retirés, durée, retirée ou non.
  final List<int> _run = [];
  double _runSeconds = 0;
  bool _committed = false;
  int _lastSlowSegment = -1;
  final Queue<double> _eles = Queue<double>();
  double _eleSum = 0;
  double? _eleRef;

  /// Distance totale, en mètres.
  double get distance => cumDist.isEmpty ? 0 : cumDist.last;

  /// Vitesse max : meilleure fenêtre pleine de 30 s ; à défaut, vitesse moyenne active.
  double get maxSpeed {
    if (_anyFull) return _maxFull;
    final span = active.isEmpty ? 0.0 : active.last;
    return span > 0 ? distance / span : 0;
  }

  /// Ajoute [p] ; [afterPause] : une pause manuelle sépare [p] du point précédent.
  void add(TrackPoint p, {bool afterPause = false}) {
    final i = points.length;
    points.add(p);
    if (i == 0) {
      final lead = p.odometer == null ? 0.0 : leadSeconds, meters = p.odometer ?? 0.0;
      leadMoving = !autoPause || meters >= sport.autoPauseSpeed * lead ? lead : 0;
      moving = leadMoving;
      clock.add(lead);
      active.add(lead);
      cumDist.add(meters);
      segDt.add(0);
      segDist.add(0);
      autoPaused.add(false);
      speed.add(0);
      _elevation(p, reset: true);
      return;
    }
    final c = clock[0] + secondsBetween(points.first.time, p.time);
    final dt = afterPause ? 0.0 : math.max(0.0, c - clock[i - 1]);
    final d = _meters(points[i - 1], p, afterPause: afterPause);
    clock.add(c);
    active.add(active[i - 1] + dt);
    cumDist.add(cumDist[i - 1] + d);
    segDt.add(dt);
    segDist.add(d);
    autoPaused.add(false);
    moving += dt;
    if (afterPause) {
      _boundary = i;
      _pauseStart = i;
      _marked = i;
    }
    _autoPause(i);
    _speed(i);
    _elevation(p, reset: afterPause);
  }

  /// Mètres entre deux points consécutifs. À travers une pause, la montre n'ajoute que les
  /// derniers mètres avant l'arrêt du chrono : ils comptent, pour finir sur sa distance.
  double _meters(TrackPoint a, TrackPoint b, {required bool afterPause}) {
    if ((a.odometer, b.odometer) case (final from?, final to?)) return math.max(0, to - from);
    return afterPause ? 0 : pointDistance(a, b);
  }

  void _autoPause(int i) {
    if (!autoPause) return;
    final limit = clock[i] - autoPauseMinSeconds;
    while (_pauseStart + 1 < i && clock[_pauseStart + 1] <= limit) {
      _pauseStart++;
    }
    final j = _pauseStart;
    if (j < _boundary || j >= i || clock[j] > limit) return;
    final span = clock[i] - clock[j];
    final threshold = sport.autoPauseSpeed;
    if (pointDistance(points[j], points[i]) >= threshold * span) return;
    // Un segment rapide en fin de fenêtre lente peut être un vrai départ : jugé au point
    // suivant. Plus tôt dans une fenêtre lente, un segment rapide qui suit un segment lent est
    // un saut du bruit GPS : il prolonge la suite au lieu de la casser (relecture S4 3.4). Le
    // segment rapide d'arrivée, avant le premier segment lent, reste compté.
    var marked = i;
    for (var k = math.max(j + 1, _marked + 1); k <= i; k++) {
      final fast = segDist[k] >= autoPauseMovingFactor * threshold * segDt[k] && segDist[k] > 0;
      if (fast && k == i) {
        marked = i - 1;
      } else if (!fast || _lastSlowSegment == k - 1) {
        _slow(k);
      }
    }
    _marked = marked;
  }

  /// Segment [k] lent : il prolonge la suite en cours (ou en commence une) ; la suite sort du
  /// temps de déplacement dès qu'elle atteint `autoPauseMinSeconds`.
  void _slow(int k) {
    if (k != _lastSlowSegment + 1) {
      _run.clear();
      _runSeconds = 0;
      _committed = false;
    }
    _lastSlowSegment = k;
    _runSeconds += segDt[k];
    _run.add(k);
    if (!_committed && _runSeconds < autoPauseMinSeconds) return;
    _committed = true;
    for (final r in _run) {
      autoPaused[r] = true;
      moving -= segDt[r];
    }
    _run.clear();
  }

  void _speed(int i) {
    final limit = active[i] - speedWindowSeconds;
    while (_speedStart + 1 < i && active[_speedStart + 1] <= limit) {
      _speedStart++;
    }
    final j = _speedStart;
    final span = active[i] - active[j];
    speed.add(span > 0 ? (cumDist[i] - cumDist[j]) / span : 0.0);
    final maxLimit = active[i] - maxSpeedWindowSeconds;
    while (_maxStart + 1 < i && active[_maxStart + 1] <= maxLimit) {
      _maxStart++;
    }
    final m = _maxStart;
    final maxSpan = active[i] - active[m];
    if (active[m] <= maxLimit && maxSpan > 0) {
      final v = (cumDist[i] - cumDist[m]) / maxSpan;
      _anyFull = true;
      if (v > _maxFull) _maxFull = v;
    }
  }

  void _elevation(TrackPoint p, {required bool reset}) {
    if (reset) {
      _eles.clear();
      _eleSum = 0;
      _eleRef = null;
    }
    final e = p.ele;
    if (e == null || !e.isFinite) {
      smoothEle.add(null);
      return;
    }
    _eles.addLast(e);
    _eleSum += e;
    if (_eles.length > elevationSmoothingPoints) _eleSum -= _eles.removeFirst();
    final s = _eleSum / _eles.length;
    smoothEle.add(s);
    var up = gain ?? 0, down = loss ?? 0;
    final ref = _eleRef;
    if (ref == null) {
      _eleRef = s;
    } else if (s - ref >= elevationHysteresis) {
      up += s - ref;
      _eleRef = s;
    } else if (ref - s >= elevationHysteresis) {
      down += ref - s;
      _eleRef = s;
    }
    gain = up;
    loss = down;
  }
}
