/// Statistiques en direct pendant l'enregistrement.
library;

import 'models.dart';
import 'sport.dart';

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
class LiveTracker {
  /// Crée un suivi pour [sport] ; [autoPause] active la pause automatique.
  LiveTracker(this.sport, {this.autoPause = true});

  /// Sport enregistré (seuils de filtrage et de pause automatique).
  final Sport sport;

  /// Vrai si la pause automatique est active.
  final bool autoPause;

  /// Ajoute un point brut. Le suivi filtre lui-même, avec les règles de `cleanTrack`
  /// (précision > 25 m, saut impossible, doublon de temps). Un point reçu pendant une pause
  /// manuelle est ignoré.
  void add(TrackPoint p) {
    throw UnimplementedError();
  }

  /// Commence une pause manuelle à l'instant [at] (UTC).
  void pause(DateTime at) {
    throw UnimplementedError();
  }

  /// Termine la pause manuelle en cours à l'instant [at] (UTC).
  void resume(DateTime at) {
    throw UnimplementedError();
  }

  /// État actuel.
  LiveSnapshot get snapshot {
    throw UnimplementedError();
  }

  /// Points gardés, dans l'ordre : ce sont les `points` de l'activité à la fin.
  List<TrackPoint> get points {
    throw UnimplementedError();
  }

  /// Pauses manuelles terminées, dans l'ordre. Une pause en cours n'y figure pas : pour finir
  /// une sortie en pause, l'enregistreur appelle d'abord [resume].
  List<TimeRange> get pauses {
    throw UnimplementedError();
  }
}
