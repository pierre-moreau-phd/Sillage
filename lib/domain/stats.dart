/// Nettoyage du tracé et statistiques d'une activité.
library;

import 'equality.dart';
import 'json.dart';
import 'models.dart';
import 'sport.dart';
import 'src/stats_compute.dart';
import 'src/track_filter.dart';

/// Précision horizontale au-delà de laquelle `cleanTrack` retire un point, en mètres.
const double maxAccuracy = 25;

/// Durée minimale sous `Sport.autoPauseSpeed` pour déclencher la pause automatique, en secondes.
const double autoPauseMinSeconds = 5;

/// Fenêtre de lissage de la vitesse en direct et du profil de vitesse, en secondes.
const double speedWindowSeconds = 10;

/// Fenêtre de la vitesse (et de l'allure) maximale, en secondes de temps actif : la meilleure
/// moyenne sur 30 s. Sur 10 s, un saut du bruit GPS au départ faisait le maximum (essai S4 m4) ;
/// la courbe d'allure est lissée sur la même durée.
const double maxSpeedWindowSeconds = 30;

/// Hystérésis du dénivelé : une variation d'altitude n'est comptée qu'au-delà de ce seuil, en m.
const double elevationHysteresis = 3;

/// Nombre maximal de points des profils d'altitude et de vitesse.
const int maxProfilePoints = 300;

/// Un kilomètre de l'activité (le dernier peut être partiel).
class Split {
  /// Crée un découpage.
  const Split({required this.index, required this.meters, required this.seconds, this.eleDelta});

  /// Lit un découpage écrit par [toJson].
  factory Split.fromJson(Map<String, Object?> json) => Split(
    index: json['index']! as int,
    meters: readDouble(json['meters']),
    seconds: readDouble(json['seconds']),
    eleDelta: readDoubleOrNull(json['eleDelta']),
  );

  /// Rang, à partir de 1.
  final int index;

  /// Longueur en mètres : 1000, sauf le dernier, partiel.
  final double meters;

  /// Temps de déplacement en secondes (hors pauses manuelles et automatiques).
  final double seconds;

  /// Altitude d'arrivée moins altitude de départ, en mètres ; null sans altitude.
  final double? eleDelta;

  /// Forme JSON (clés `index`, `meters`, `seconds`, `eleDelta`).
  Map<String, Object?> toJson() => {
    'index': index,
    'meters': meters,
    'seconds': seconds,
    'eleDelta': eleDelta,
  };

  @override
  bool operator ==(Object other) =>
      other is Split &&
      other.index == index &&
      other.meters == meters &&
      other.seconds == seconds &&
      other.eleDelta == eleDelta;

  @override
  int get hashCode => Object.hash(index, meters, seconds, eleDelta);
}

/// Statistiques calculées d'une activité (rangées en JSON par la couche données).
class ActivityStats {
  /// Crée des statistiques.
  const ActivityStats({
    required this.distance,
    required this.elapsed,
    required this.moving,
    required this.avgSpeed,
    required this.maxSpeed,
    this.elevationGain,
    this.elevationLoss,
    this.avgHr,
    this.maxHr,
    this.splits = const [],
    this.bestEfforts = const {},
    this.elevationProfile = const [],
    this.speedProfile = const [],
  });

  /// Lit des statistiques écrites par [toJson].
  factory ActivityStats.fromJson(Map<String, Object?> json) => ActivityStats(
    distance: readDouble(json['distance']),
    elapsed: readDouble(json['elapsed']),
    moving: readDouble(json['moving']),
    avgSpeed: readDouble(json['avgSpeed']),
    maxSpeed: readDouble(json['maxSpeed']),
    elevationGain: readDoubleOrNull(json['elevationGain']),
    elevationLoss: readDoubleOrNull(json['elevationLoss']),
    avgHr: json['avgHr'] as int?,
    maxHr: json['maxHr'] as int?,
    splits: [
      for (final s in json['splits']! as List<Object?>) Split.fromJson(s! as Map<String, Object?>),
    ],
    bestEfforts: {
      for (final e in (json['bestEfforts']! as Map<String, Object?>).entries)
        int.parse(e.key): readDouble(e.value),
    },
    elevationProfile: readPairs(json['elevationProfile']),
    speedProfile: readPairs(json['speedProfile']),
  );

  /// Distance, en mètres.
  final double distance;

  /// Temps total du premier au dernier point, en secondes ; avec la distance de la montre, depuis
  /// le départ du chrono.
  final double elapsed;

  /// Temps de déplacement en secondes : hors pauses manuelles et hors pause automatique.
  final double moving;

  /// Vitesse moyenne en m/s = [distance] / [moving] (0 si [moving] est nul).
  final double avgSpeed;

  /// Vitesse maximale en m/s : meilleure moyenne sur `maxSpeedWindowSeconds` (30 s).
  final double maxSpeed;

  /// Dénivelé positif en mètres : celui de Garmin s'il est connu (`WatchData.ascent`), sinon
  /// calculé, hystérésis de 3 m ; null sans altitude.
  final double? elevationGain;

  /// Dénivelé négatif en mètres (valeur positive), de même origine ; null sans altitude.
  final double? elevationLoss;

  /// Fréquence cardiaque moyenne (battements/min) ; null si le fichier n'en a pas.
  final int? avgHr;

  /// Fréquence cardiaque maximale (battements/min) ; null si le fichier n'en a pas.
  final int? maxHr;

  /// Découpage par kilomètre ; le dernier est partiel.
  final List<Split> splits;

  /// Distance cible (m, voir `bestEffortTargets`) → meilleur temps (s) dans l'activité.
  /// Seules les cibles atteintes y figurent.
  final Map<int, double> bestEfforts;

  /// Profil d'altitude : (distance en m, altitude en m), au plus 300 points ; vide sans altitude.
  final List<(double distance, double ele)> elevationProfile;

  /// Profil de vitesse lissée : (distance en m, vitesse en m/s), au plus 300 points.
  final List<(double distance, double speed)> speedProfile;

  /// Les mêmes avec le dénivelé du résumé Garmin ; null : inchangé.
  ActivityStats withElevation({double? gain, double? loss}) => ActivityStats(
    distance: distance,
    elapsed: elapsed,
    moving: moving,
    avgSpeed: avgSpeed,
    maxSpeed: maxSpeed,
    elevationGain: gain ?? elevationGain,
    elevationLoss: loss ?? elevationLoss,
    avgHr: avgHr,
    maxHr: maxHr,
    splits: splits,
    bestEfforts: bestEfforts,
    elevationProfile: elevationProfile,
    speedProfile: speedProfile,
  );

  /// Forme JSON. `bestEfforts` a des clés texte (`"5000"`), les profils sont des paires `[a, b]`.
  Map<String, Object?> toJson() => {
    'distance': distance,
    'elapsed': elapsed,
    'moving': moving,
    'avgSpeed': avgSpeed,
    'maxSpeed': maxSpeed,
    'elevationGain': elevationGain,
    'elevationLoss': elevationLoss,
    'avgHr': avgHr,
    'maxHr': maxHr,
    'splits': [for (final s in splits) s.toJson()],
    'bestEfforts': {for (final e in bestEfforts.entries) '${e.key}': e.value},
    'elevationProfile': writePairs(elevationProfile),
    'speedProfile': writePairs(speedProfile),
  };

  @override
  bool operator ==(Object other) =>
      other is ActivityStats &&
      other.distance == distance &&
      other.elapsed == elapsed &&
      other.moving == moving &&
      other.avgSpeed == avgSpeed &&
      other.maxSpeed == maxSpeed &&
      other.elevationGain == elevationGain &&
      other.elevationLoss == elevationLoss &&
      other.avgHr == avgHr &&
      other.maxHr == maxHr &&
      sameItems(other.splits, splits) &&
      sameEntries(other.bestEfforts, bestEfforts) &&
      sameItems(other.elevationProfile, elevationProfile) &&
      sameItems(other.speedProfile, speedProfile);

  @override
  int get hashCode => Object.hash(
    distance,
    elapsed,
    moving,
    avgSpeed,
    maxSpeed,
    elevationGain,
    elevationLoss,
    avgHr,
    maxHr,
    Object.hashAll(splits),
    hashEntries(bestEfforts),
    Object.hashAll(elevationProfile),
    Object.hashAll(speedProfile),
  );
}

/// Nettoie un tracé brut : retire les points de précision > [maxAccuracy] (25 m ; un point
/// sans précision est gardé), les sauts plus rapides que `sport.maxPlausibleSpeed` et les
/// doublons de temps (même instant : le premier est gardé). Rend les points dans l'ordre du temps.
///
/// Un point aux coordonnées impossibles (hors de ±90°, ±180°, ou non finies) ou en (0, 0) est
/// aussi retiré. Les sauts sont mesurés depuis le dernier point gardé.
///
/// Recalage (S5) : un saut impossible après plus de 60 s sans point (`gapSeconds`), ou 5 points
/// refusés mais plausibles l'un après l'autre (`reanchorPoints`), font repartir le filtre du
/// nouveau point ; un premier morceau de moins de 5 points ainsi contredit (premier point
/// aberrant) est retiré. Le trou compte comme une pause : les lecteurs de fichiers l'ajoutent
/// à `Activity.pauses`, `LiveTracker` à ses `pauses` ; cette fonction ne rend que les points.
List<TrackPoint> cleanTrack(List<TrackPoint> raw, Sport sport) => cleanPoints(raw, sport);

/// Calcule les statistiques de [a].
///
/// Distances : celles de la montre si le tracé les porte (`TrackPoint.odometer`, décision 006),
/// sinon `distanceMeters` (haversine) entre points consécutifs, sauf à travers une pause manuelle. Avec [autoPause], tout passage sous `sport.autoPauseSpeed` pendant au moins
/// [autoPauseMinSeconds] (5 s) est retiré du temps de déplacement.
///
/// Précisions (S1) :
/// - pause automatique : au point i, déplacement à vol d'oiseau depuis le dernier point d'au
///   moins 5 s plus ancien ; sous le seuil, les segments de cette fenêtre sont lents, sauf ceux
///   plus rapides que deux fois le seuil ; une suite de segments lents d'au moins 5 s sort du
///   temps de déplacement ;
/// - vitesse max : meilleure vitesse moyenne sur une fenêtre de 10 s de temps actif ;
/// - dénivelé : moyenne glissante de 5 altitudes, puis hystérésis de 3 m ;
/// - kilomètres : passage de chaque kilomètre interpolé dans le segment qui le franchit ;
///   un dernier partiel de moins de 1 m est omis ;
/// - meilleurs efforts : temps écoulé (pauses comprises, comme les segments), fenêtre glissante
///   sur la distance cumulée, extrémités interpolées, O(n) par distance cible.
ActivityStats computeStats(Activity a, {bool autoPause = true}) =>
    computeActivityStats(a, autoPause: autoPause);
