/// Chiffres de la montre dans un FIT : messages `session` (18) et `time_in_zone` (216).
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import '../watch.dart';
import 'fit_decoder.dart';

/// Lit les chiffres de la première séance ; champs absents : inconnus.
///
/// `session` : chrono (8, en ms), distance (9, en cm), calories (11), effets aérobie (24) et anaérobie (137) au dixième, charge (168,
/// en 1/65536), oscillation verticale (89, 0,1 mm), contact au sol (91, 0,1 ms), ratio vertical
/// (132, 0,01 %), longueur de pas (134, 0,1 mm). Vérifié le 18-12-2026 sur une vraie sortie,
/// chiffre par chiffre, contre le résumé de Garmin Connect.
WatchData readWatchData(List<FitMessage> messages) {
  final session = messages.where((m) => m.global == 18).firstOrNull;
  double? scaled(int field, double scale) {
    final v = session?.number(field);
    return v == null ? null : v / scale;
  }

  double? positive(int field, double scale) {
    final v = scaled(field, scale);
    return v != null && v > 0 ? v : null;
  }

  final (bounds, seconds) = _zones(messages);
  return WatchData(
    distance: positive(9, 100),
    timer: positive(8, 1000),
    calories: positive(11, 1)?.toInt(),
    aerobicEffect: scaled(24, 10),
    anaerobicEffect: scaled(137, 10),
    trainingLoad: positive(168, 65536),
    stanceMs: positive(91, 10),
    oscillationCm: positive(89, 100),
    verticalRatio: positive(132, 100),
    strideMeters: positive(134, 10000),
    hrZoneBounds: bounds,
    hrZoneSeconds: seconds,
  );
}

/// Zones cardio de la séance entière (`reference_mesg` = 18) : temps (champ 2, en ms ; le
/// premier est sous la zone 1) et bornes hautes (champ 6 ; la première est le bas de la zone 1).
(List<int>, List<double>) _zones(List<FitMessage> messages) {
  for (final m in messages) {
    if (m.global != 216 || m.number(0) != 18) continue;
    final times = m.fields[2], highs = m.fields[6];
    if (times is! List || highs is! List) continue;
    final bounds = [for (final h in highs.whereType<num>()) h.toInt()];
    final zones = bounds.length - 1;
    if (zones < 1 || times.length <= zones) continue;
    final seconds = [for (final t in times.skip(1).take(zones)) t is num ? t / 1000 : 0.0];
    if (seconds.every((s) => s == 0)) continue;
    return (bounds, seconds);
  }
  return (const [], const []);
}
