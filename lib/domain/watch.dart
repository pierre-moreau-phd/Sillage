/// Chiffres calculés par la montre (fichier FIT, résumé Garmin) : Sillage les rapporte, il ne
/// les calcule pas (décision 005).
library;

import 'equality.dart';
import 'json.dart';

/// Ce que la montre dit d'une sortie, en plus du tracé. Tout champ absent est inconnu.
class WatchData {
  /// Crée les données ; vide = fichier relu, sans aucun de ces chiffres.
  const WatchData({
    this.distance,
    this.timer,
    this.calories,
    this.aerobicEffect,
    this.anaerobicEffect,
    this.trainingLoad,
    this.vo2max,
    this.stanceMs,
    this.oscillationCm,
    this.verticalRatio,
    this.strideMeters,
    this.hrZoneBounds = const [],
    this.hrZoneSeconds = const [],
  });

  /// Lit des données écrites par [toJson].
  factory WatchData.fromJson(Map<String, Object?> json) => WatchData(
    distance: readDoubleOrNull(json['distance']),
    timer: readDoubleOrNull(json['timer']),
    calories: json['calories'] as int?,
    aerobicEffect: readDoubleOrNull(json['aerobicEffect']),
    anaerobicEffect: readDoubleOrNull(json['anaerobicEffect']),
    trainingLoad: readDoubleOrNull(json['trainingLoad']),
    vo2max: readDoubleOrNull(json['vo2max']),
    stanceMs: readDoubleOrNull(json['stanceMs']),
    oscillationCm: readDoubleOrNull(json['oscillationCm']),
    verticalRatio: readDoubleOrNull(json['verticalRatio']),
    strideMeters: readDoubleOrNull(json['strideMeters']),
    hrZoneBounds: [for (final b in json['hrZoneBounds'] as List<Object?>? ?? const []) b! as int],
    hrZoneSeconds: [
      for (final s in json['hrZoneSeconds'] as List<Object?>? ?? const []) readDouble(s),
    ],
  );

  /// Distance totale (m) : la montre compte aussi les mètres courus avant le signal GPS.
  final double? distance;

  /// Durée du chrono (s), pauses exclues.
  final double? timer;

  /// Calories totales (kcal), métabolisme de base compris.
  final int? calories;

  /// Effet d'entraînement aérobie, de 0 à 5.
  final double? aerobicEffect;

  /// Effet d'entraînement anaérobie, de 0 à 5.
  final double? anaerobicEffect;

  /// Charge d'entraînement de la sortie.
  final double? trainingLoad;

  /// VO2 max estimée (ml/kg/min) au moment de la sortie.
  final double? vo2max;

  /// Temps de contact au sol moyen, en millisecondes.
  final double? stanceMs;

  /// Oscillation verticale moyenne, en centimètres.
  final double? oscillationCm;

  /// Ratio vertical moyen (oscillation ÷ longueur de pas), en pour cent.
  final double? verticalRatio;

  /// Longueur de pas moyenne, en mètres.
  final double? strideMeters;

  /// Bornes des zones cardio en bpm : bas de la zone 1, puis haut de chaque zone (n + 1 valeurs).
  final List<int> hrZoneBounds;

  /// Secondes passées dans chaque zone cardio (n valeurs) ; vide si inconnu.
  final List<double> hrZoneSeconds;

  /// Copie avec la VO2 max du résumé Garmin (absente du FIT) ; null : inchangée.
  WatchData withVo2max(double? value) => value == null
      ? this
      : WatchData(
          distance: distance,
          timer: timer,
          calories: calories,
          aerobicEffect: aerobicEffect,
          anaerobicEffect: anaerobicEffect,
          trainingLoad: trainingLoad,
          vo2max: value,
          stanceMs: stanceMs,
          oscillationCm: oscillationCm,
          verticalRatio: verticalRatio,
          strideMeters: strideMeters,
          hrZoneBounds: hrZoneBounds,
          hrZoneSeconds: hrZoneSeconds,
        );

  /// Forme JSON, sans les champs inconnus.
  Map<String, Object?> toJson() => {
    'distance': ?distance,
    'timer': ?timer,
    'calories': ?calories,
    'aerobicEffect': ?aerobicEffect,
    'anaerobicEffect': ?anaerobicEffect,
    'trainingLoad': ?trainingLoad,
    'vo2max': ?vo2max,
    'stanceMs': ?stanceMs,
    'oscillationCm': ?oscillationCm,
    'verticalRatio': ?verticalRatio,
    'strideMeters': ?strideMeters,
    if (hrZoneBounds.isNotEmpty) 'hrZoneBounds': hrZoneBounds,
    if (hrZoneSeconds.isNotEmpty) 'hrZoneSeconds': hrZoneSeconds,
  };

  List<Object?> get _scalars => [
    distance,
    timer,
    calories,
    aerobicEffect,
    anaerobicEffect,
    trainingLoad,
    vo2max,
    stanceMs,
    oscillationCm,
    verticalRatio,
    strideMeters,
  ];

  @override
  bool operator ==(Object other) =>
      other is WatchData &&
      sameItems(other._scalars, _scalars) &&
      sameItems(other.hrZoneBounds, hrZoneBounds) &&
      sameItems(other.hrZoneSeconds, hrZoneSeconds);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(_scalars),
    Object.hashAll(hrZoneBounds),
    Object.hashAll(hrZoneSeconds),
  );
}
