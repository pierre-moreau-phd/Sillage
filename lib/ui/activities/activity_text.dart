/// Textes de l'onglet Activités : dates, distances de record, allure ou vitesse selon le sport.
library;

import 'package:intl/intl.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';

/// Date courte d'une ligne de liste (« lun. 2 nov. 2026 · 07:30 »), heure locale.
String listDate(DateTime start) {
  final local = start.toLocal();
  return '${DateFormat.yMMMEd('fr').format(local)} · ${DateFormat.Hm('fr').format(local)}';
}

/// Date longue du détail (« lundi 2 novembre 2026 à 07:30 »), heure locale.
String detailDate(AppText t, DateTime start) {
  final local = start.toLocal();
  return t.activityDate(
    DateFormat.yMMMMEEEEd('fr').format(local),
    DateFormat.Hm('fr').format(local),
  );
}

/// Libellé d'une distance de record (`bestEffortTargets`) : « 400 m », « 5 km », « Marathon ».
String recordTargetLabel(AppText t, int meters) => switch (meters) {
  1609 => t.activityRecordMile,
  21097 => t.activityRecordHalf,
  42195 => t.activityRecordMarathon,
  < 1000 => '$meters ${t.unitMeters}',
  _ => '${NumberFormat('0.###', 'fr').format(meters / 1000)} ${t.unitKm}',
};

/// Vitesse moyenne (m/s) mise en forme selon le sport : km/h pour le vélo, sinon allure
/// (s/km = 1000 / vitesse). Vitesse nulle (aucun temps de déplacement) : « – ».
String speedOrPace(Sport sport, double metersPerSecond) {
  if (metersPerSecond <= 0 || !metersPerSecond.isFinite) return unknownValue;
  return showsSpeed(sport) ? formatKmh(metersPerSecond) : formatPace(1000 / metersPerSecond);
}

/// [speedOrPace] suivi de son unité.
String measure(AppText t, Sport sport, double metersPerSecond) =>
    '${speedOrPace(sport, metersPerSecond)} ${speedOrPaceUnit(t, sport)}';

/// Unité de la cadence : pas par minute à pied, tours par minute à vélo.
String cadenceUnit(AppText t, Sport sport) => sport == Sport.ride ? t.unitRpm : t.unitSteps;

/// Unité de [speedOrPace].
String speedOrPaceUnit(AppText t, Sport sport) => showsSpeed(sport) ? t.unitKmh : t.unitPace;

/// Libellé de [speedOrPace].
String speedOrPaceLabel(AppText t, Sport sport) => showsSpeed(sport) ? t.figureSpeed : t.figurePace;
