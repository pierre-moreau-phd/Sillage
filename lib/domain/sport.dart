/// Sports enregistrés par Sillage, avec leurs seuils.
library;

/// Sport d'une activité. Sérialisé par son nom (`run`, `ride`, `walk`, `hike`).
enum Sport {
  /// Course à pied.
  run(autoPauseSpeed: 0.8, maxPlausibleSpeed: 12),

  /// Vélo.
  ride(autoPauseSpeed: 1.5, maxPlausibleSpeed: 30),

  /// Marche.
  walk(autoPauseSpeed: 0.4, maxPlausibleSpeed: 5),

  /// Randonnée.
  hike(autoPauseSpeed: 0.4, maxPlausibleSpeed: 5);

  const Sport({required this.autoPauseSpeed, required this.maxPlausibleSpeed});

  /// Seuil de pause automatique, en m/s : sous cette vitesse pendant au moins
  /// `autoPauseMinSeconds` (5 s), le temps n'est pas compté comme temps de déplacement.
  /// Course 0,8 ; vélo 1,5 ; marche et randonnée 0,4.
  final double autoPauseSpeed;

  /// Vitesse au-delà de laquelle un point est un saut GPS impossible pour ce sport, en m/s
  /// (règle de `cleanTrack`). Course 12 (43 km/h) ; vélo 30 (108 km/h) ; marche et randonnée 5.
  final double maxPlausibleSpeed;
}
