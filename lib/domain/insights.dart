/// Analyse détaillée d'une sortie : calculée à l'affichage, à partir du tracé, jamais rangée.
library;

import 'models.dart';
import 'src/insights_compute.dart';

/// Écart minimal de l'échelle de couleur du tracé, en part de la vitesse médiane : une sortie
/// parfaitement régulière ne doit pas faire passer le bruit du GPS pour des accélérations.
const double minSpeedSpread = 0.1;

/// Distance minimale (m) pour comparer les deux moitiés d'une sortie.
const double halvesMinDistance = 2000;

/// Temps de déplacement minimal (s) pour parler de dérive cardiaque.
const double driftMinSeconds = 1200;

/// Analyse d'une sortie. Une liste vide ou un champ null : donnée absente du tracé.
class ActivityInsights {
  /// Crée une analyse.
  const ActivityInsights({
    required this.speeds,
    required this.seconds,
    this.speedRange,
    this.hrProfile = const [],
    this.cadenceProfile = const [],
    this.powerProfile = const [],
    this.splitHr = const [],
    this.avgCadence,
    this.maxCadence,
    this.avgPower,
    this.maxPower,
    this.minElevation,
    this.maxElevation,
    this.flatSpeed,
    this.halves,
    this.hrDrift,
  });

  /// Vitesse (m/s) à chaque point : moyenne sur 30 s de déplacement centrées ; null à l'arrêt.
  final List<double?> speeds;

  /// Temps de déplacement (s) du segment qui finit à chaque point.
  final List<double> seconds;

  /// Échelle de couleur du tracé (m/s), propre à cette sortie : vitesses dépassées 95 % et 5 %
  /// du temps, écartées d'au moins [minSpeedSpread]. Null sans vitesse.
  final (double slow, double fast)? speedRange;

  /// Fréquence cardiaque le long de la distance : (m, bpm).
  final List<(double, double)> hrProfile;

  /// Cadence le long de la distance, moyenne sur 30 s : (m, par minute).
  final List<(double, double)> cadenceProfile;

  /// Puissance le long de la distance, moyenne sur 30 s : (m, W).
  final List<(double, double)> powerProfile;

  /// Fréquence cardiaque moyenne de chaque kilomètre ; null sans mesure.
  final List<int?> splitHr;

  /// Cadence moyenne, arrêts exclus.
  final int? avgCadence;

  /// Cadence maximale.
  final int? maxCadence;

  /// Puissance moyenne (W), zéros compris.
  final int? avgPower;

  /// Puissance maximale (W).
  final int? maxPower;

  /// Altitude la plus basse (m), lissée.
  final double? minElevation;

  /// Altitude la plus haute (m), lissée.
  final double? maxElevation;

  /// Vitesse équivalente sur le plat (m/s), course seulement : chaque mètre est pondéré par le
  /// coût énergétique de sa pente (Minetti et al., 2002), pente mesurée sur 100 m.
  final double? flatSpeed;

  /// Vitesse moyenne (m/s) de chaque moitié de la distance ; null sous [halvesMinDistance].
  final (double first, double second)? halves;

  /// Dérive cardiaque : baisse du rapport vitesse ÷ cardio entre la première et la seconde
  /// moitié du temps (0,05 = 5 %) ; null sous [driftMinSeconds] ou si le cardio est troué.
  final double? hrDrift;

  /// Place de chaque point dans [speedRange], de 0 (lent) à 1 (rapide) ; null à l'arrêt.
  List<double?> get levels {
    final range = speedRange;
    if (range == null) return List.filled(speeds.length, null);
    final (slow, fast) = range;
    return [
      for (final v in speeds)
        v == null ? null : ((v - slow) / (fast - slow)).clamp(0.0, 1.0).toDouble(),
    ];
  }
}

/// Analyse [a] ; [autoPause] : la même pause automatique que ses statistiques.
ActivityInsights computeInsights(Activity a, {bool autoPause = true}) =>
    analyzeActivity(a, autoPause: autoPause);

/// Cadence moyenne de [points], arrêts exclus ; null si aucun n'en a.
int? averageCadence(List<TrackPoint> points) => meanCadence(points);

/// Temps passé dans une tranche d'allure (s/km) ou de vitesse (km/h).
class SpeedBand {
  /// Crée une tranche [from, to[ ; null : ouverte de ce côté.
  const SpeedBand(this.from, this.to, this.seconds);

  /// Borne basse, comprise.
  final double? from;

  /// Borne haute, exclue.
  final double? to;

  /// Temps de déplacement dans la tranche.
  final double seconds;
}

/// Répartition du temps de déplacement par tranche d'allure ([pace], s/km) ou de vitesse (km/h).
///
/// Pas : le plus fin qui couvre 90 % du temps en 6 tranches au plus ; le reste va dans deux
/// tranches ouvertes. Vide sans vitesse.
List<SpeedBand> speedBands(ActivityInsights i, {required bool pace}) => bandsOf(i, pace: pace);
