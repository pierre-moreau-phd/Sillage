/// Mise en forme des mesures (français) : durées, distances, allures, vitesses, dénivelés.
///
/// Rien d'inventé : une mesure inconnue s'affiche « – ».
library;

import 'package:intl/intl.dart';

/// Marque d'une valeur inconnue.
const String unknownValue = '–';

final _km = NumberFormat('0.00', 'fr');
final _kmh = NumberFormat('0.0', 'fr');
final _meters = NumberFormat('0', 'fr');

/// Durée : `m:ss` sous une heure, `h:mm:ss` au-delà.
String formatDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600, m = total ~/ 60 % 60, s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h == 0) return '$m:$ss';
  return '$h:${m.toString().padLeft(2, '0')}:$ss';
}

/// Durée donnée en secondes (voir [formatDuration]).
String formatSeconds(double seconds) => formatDuration(Duration(seconds: seconds.floor()));

/// Distance en kilomètres, deux décimales (`1,23`), à partir de mètres.
String formatKm(double meters) => _km.format(meters / 1000);

/// Allure `m:ss` (par km) à partir de secondes par km ; [unknownValue] si null ou absurde
/// (plus d'une heure au kilomètre).
String formatPace(double? secondsPerKm) {
  if (secondsPerKm == null || !secondsPerKm.isFinite || secondsPerKm >= 3600) return unknownValue;
  return formatDuration(Duration(seconds: secondsPerKm.round()));
}

/// Vitesse en km/h, une décimale (`24,3`), à partir de m/s ; [unknownValue] si inconnue (null
/// ou non finie).
String formatKmh(double? metersPerSecond) => metersPerSecond == null || !metersPerSecond.isFinite
    ? unknownValue
    : _kmh.format(metersPerSecond * 3.6);

/// Nombre à une décimale (`7,6`), ou deux si [digits] vaut 2 (`0,80`) ; signe moins typographique.
String formatDecimal(double value, {int digits = 1}) =>
    (digits == 2 ? _km : _kmh).format(value).replaceFirst('-', '−');

/// Dénivelé en mètres entiers ; [unknownValue] si null.
String formatMeters(double? meters) => meters == null ? unknownValue : _meters.format(meters);
