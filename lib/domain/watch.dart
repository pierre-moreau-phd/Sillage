/// Chiffres calculés par la montre (fichier FIT, résumé Garmin) : Sillage les rapporte, il ne
/// les calcule pas (décision 005).
library;

import 'equality.dart';
import 'json.dart';

/// Version de la lecture des fichiers Garmin : une sortie rangée par une version plus ancienne
/// est relue à la synchro. 1 : chiffres de la montre (S6) ; 2 : distance de la montre (S7) ; 3 :
/// dénivelé du résumé Garmin (S8).
const int watchReaderVersion = 3;

/// Chiffres que seul le résumé Garmin Connect donne, pas le fichier ; null : inconnu.
typedef SummaryFigures = ({double? vo2max, double? ascent, double? descent});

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
    this.ascent,
    this.descent,
    this.leadSeconds = 0,
    this.reader = 0,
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
    ascent: readDoubleOrNull(json['ascent']),
    descent: readDoubleOrNull(json['descent']),
    leadSeconds: readDoubleOrNull(json['leadSeconds']) ?? 0,
    reader: json['reader'] as int? ?? 0,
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

  /// Dénivelé positif (m) du résumé Garmin Connect, corrigé par Garmin. Le fichier en a un autre,
  /// brut, souvent double : il n'est pas lu (décision 007).
  final double? ascent;

  /// Dénivelé négatif (m, valeur positive) du même résumé.
  final double? descent;

  /// Secondes de chrono avant le premier point GPS (les mètres : `TrackPoint.odometer` du
  /// premier point) ; 0 si la distance de la montre n'est pas utilisée.
  final double leadSeconds;

  /// Version de lecture ([watchReaderVersion]) d'une sortie Garmin ; 0 si elle n'est pas connue.
  final int reader;

  /// Copie ; null (ou inconnu dans [summary]) : inchangé.
  WatchData copyWith({SummaryFigures? summary, double? leadSeconds, int? reader}) => WatchData(
    distance: distance,
    timer: timer,
    calories: calories,
    aerobicEffect: aerobicEffect,
    anaerobicEffect: anaerobicEffect,
    trainingLoad: trainingLoad,
    vo2max: summary?.vo2max ?? vo2max,
    stanceMs: stanceMs,
    oscillationCm: oscillationCm,
    verticalRatio: verticalRatio,
    strideMeters: strideMeters,
    hrZoneBounds: hrZoneBounds,
    hrZoneSeconds: hrZoneSeconds,
    ascent: summary?.ascent ?? ascent,
    descent: summary?.descent ?? descent,
    leadSeconds: leadSeconds ?? this.leadSeconds,
    reader: reader ?? this.reader,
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
    'ascent': ?ascent,
    'descent': ?descent,
    if (leadSeconds > 0) 'leadSeconds': leadSeconds,
    if (reader > 0) 'reader': reader,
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
    ascent,
    descent,
    leadSeconds,
    reader,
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
