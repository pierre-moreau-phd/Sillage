/// Lecture TCX (Garmin Training Center).
library;

import '../models.dart';
import '../sport.dart';
import '../src/import_guard.dart';
import '../src/text_values.dart';
import '../src/track_filter.dart';
import '../src/xml_lite.dart';
import '../stats.dart';

/// Lit une activité TCX : les `Trackpoint` avec position de tous les `Lap`, dans l'ordre.
///
/// Rend une activité de source `tcx`, d'identifiant neuf (`newId`), aux points nettoyés
/// (`cleanTrack`) ; sport d'après l'attribut `Sport` (`Running` → run, `Biking` → ride,
/// `walk` sinon) ; nom = `Notes` ou vide ; fréquence cardiaque si présente.
/// Lève `FormatException` avec un message clair si le XML est invalide ou sans point GPS.
///
/// Précisions (S1) : on lit le premier `Activity` de `Activities` (sport et nom) et les
/// `Trackpoint` de tous ses `Lap` et `Track` ; un point sans `Time` ou sans `Position` est
/// ignoré. Les coupures entre `Track` ne deviennent pas des pauses.
///
/// [sport], s'il est fourni, prime sur le sport du fichier, pour le nettoyage (plafond de
/// vitesse) comme pour `Activity.sport` (fichier sans type, sport connu par ailleurs).
Activity parseTcx(String xml, {Sport? sport}) => guardImport('TCX', () {
  final root = parseXml(xml);
  if (root.name != 'TrainingCenterDatabase') {
    throw FormatException('Ce fichier n\'est pas un TCX (racine <${root.name}>).');
  }
  final activity = root.child('Activities')?.child('Activity');
  if (activity == null) throw const FormatException('Ce TCX ne contient aucune activité.');
  final raw = <TrackPoint>[];
  for (final lap in activity.all('Lap')) {
    for (final track in lap.all('Track')) {
      for (final tp in track.all('Trackpoint')) {
        final p = _point(tp);
        if (p != null) raw.add(p);
      }
    }
  }
  if (raw.isEmpty) throw const FormatException('Ce TCX ne contient aucun point GPS.');
  final chosen =
      sport ??
      switch (activity.attributes['Sport']?.trim().toLowerCase()) {
        'running' => Sport.run,
        'biking' => Sport.ride,
        _ => Sport.walk,
      };
  return importedActivity(
    format: 'TCX',
    source: ActivitySource.tcx,
    sport: chosen,
    name: activity.child('Notes')?.text ?? '',
    points: cleanTrack(raw, chosen),
  );
});

TrackPoint? _point(XmlNode tp) {
  final timeText = tp.child('Time')?.text;
  final position = tp.child('Position');
  if (timeText == null || position == null) return null;
  final time = parseIsoUtc(timeText);
  final lat = double.tryParse(position.child('LatitudeDegrees')?.text ?? '');
  final lon = double.tryParse(position.child('LongitudeDegrees')?.text ?? '');
  if (time == null || lat == null || lon == null || !validCoordinates(lat, lon)) return null;
  final ele = double.tryParse(tp.child('AltitudeMeters')?.text ?? '');
  final hr = double.tryParse(tp.child('HeartRateBpm')?.child('Value')?.text ?? '');
  return TrackPoint(
    time: time,
    lat: lat,
    lon: lon,
    ele: ele != null && ele.isFinite ? ele : null,
    hr: hr != null && hr.isFinite && hr > 0 && hr < 300 ? hr.round() : null,
  );
}
