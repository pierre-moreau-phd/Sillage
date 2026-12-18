/// Lecture et écriture GPX 1.1.
library;

import '../circuits.dart';
import '../file_error.dart';
import '../models.dart';
import '../sport.dart';
import '../src/import_guard.dart';
import '../src/text_values.dart';
import '../src/track_filter.dart';
import '../src/xml_lite.dart';

/// Lit une activité GPX (1.0 ou 1.1) : tous les `trkpt` de toutes les traces, dans l'ordre.
///
/// Rend une activité de source `gpx`, d'identifiant neuf (`newId`), aux points nettoyés
/// (`cleanTrack`) ; nom = `trk/name` (vide sinon) ; sport d'après `trk/type` (`other` sinon).
/// Lève `FileFormatException` si le XML est invalide (`corrupt`), n'est pas un GPX
/// (`wrongFormat`) ou s'il n'y a aucun point horodaté (`noPoints`).
///
/// Précisions (S1) : un `trkpt` sans `time` ou sans coordonnées lisibles est ignoré ; la
/// fréquence cardiaque est lue dans le premier élément `hr` de ses `extensions` (Garmin
/// `gpxtpx:hr` et équivalents) ; `type` accepte les libellés usuels (`running`, `cycling`,
/// `hiking`, `Run`…) et les types numériques des anciens GPX de Strava (1, 4, 9, 10). Les
/// coupures entre `trkseg` ne deviennent pas des pauses (elles marquent aussi des pertes de
/// signal) ; seuls les trous du nettoyage (saut impossible après un silence, recalage : voir
/// `cleanTrack`) deviennent des pauses.
///
/// [sport], s'il est fourni, prime sur le sport du fichier, pour le nettoyage (plafond de
/// vitesse) comme pour `Activity.sport` (fichier sans type, sport connu par ailleurs).
Activity parseGpx(String xml, {Sport? sport}) => guardImport(() {
  final root = parseXml(xml);
  if (root.name != 'gpx') throw FileFormatException(FileError.wrongFormat, '<${root.name}>');
  final tracks = root.all('trk').toList();
  final first = tracks.isEmpty ? null : tracks.first;
  final raw = <TrackPoint>[];
  for (final trk in tracks) {
    for (final seg in trk.all('trkseg')) {
      for (final pt in seg.all('trkpt')) {
        final p = _point(pt);
        if (p != null) raw.add(p);
      }
    }
  }
  if (raw.isEmpty) throw const FileFormatException(FileError.noPoints, 'aucun trkpt horodaté');
  final chosen = sport ?? sportFromLabel(first?.child('type')?.text ?? '') ?? Sport.other;
  return importedActivity(
    source: ActivitySource.gpx,
    sport: chosen,
    // Nom du tracé, à défaut celui des métadonnées (relecture S4 3.9).
    name: [
      first?.child('name')?.text,
      root.child('metadata')?.child('name')?.text,
    ].firstWhere((n) => n != null && n.isNotEmpty, orElse: () => '')!,
    raw: raw,
  );
});

TrackPoint? _point(XmlNode pt) {
  final lat = double.tryParse(pt.attributes['lat'] ?? '');
  final lon = double.tryParse(pt.attributes['lon'] ?? '');
  final timeText = pt.child('time')?.text;
  if (lat == null || lon == null || timeText == null) return null;
  final time = parseIsoUtc(timeText);
  if (time == null || !validCoordinates(lat, lon)) return null;
  final ele = double.tryParse(pt.child('ele')?.text ?? '');
  final hrText = pt.child('extensions')?.descendant('hr')?.text;
  final hr = hrText == null ? null : double.tryParse(hrText);
  return TrackPoint(
    time: time,
    lat: lat,
    lon: lon,
    ele: ele != null && ele.isFinite ? ele : null,
    hr: hr != null && hr.isFinite && hr > 0 && hr < 300 ? hr.round() : null,
  );
}

/// Écrit [a] en GPX 1.1 : nom, type (sport), points avec altitude et horodatage UTC, fréquence
/// cardiaque en extension `gpxtpx:hr` si présente. Relire le résultat avec [parseGpx] redonne
/// les mêmes points, le même nom et le même sport.
///
/// Précisions (S1) : coordonnées et altitude écrites au plus court qui relit le même nombre
/// (jamais en notation exponentielle) ; heures en UTC, millisecondes si non nulles ; un nouveau
/// `trkseg` après chaque pause manuelle (information gardée pour les autres logiciels ; Sillage
/// ne la relit pas). `type` : `running`, `cycling`, `walking`, `hiking` ou `other`.
String toGpx(Activity a) {
  final breaks = pauseBreaks(a.points, a.pauses);
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<gpx version="1.1" creator="Sillage" xmlns="http://www.topografix.com/GPX/1/1" '
      'xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">',
    )
    ..writeln('  <metadata><time>${_time(a.start)}</time></metadata>')
    ..writeln('  <trk>')
    ..writeln('    <name>${escapeXml(a.name)}</name>')
    ..writeln('    <type>${_gpxType(a.sport)}</type>')
    ..writeln('    <trkseg>');
  for (var i = 0; i < a.points.length; i++) {
    final p = a.points[i];
    if (breaks[i]) b.writeln('    </trkseg>\n    <trkseg>');
    b.write('      <trkpt lat="${_num(p.lat)}" lon="${_num(p.lon)}">');
    final ele = p.ele;
    if (ele != null) b.write('<ele>${_num(ele)}</ele>');
    b.write('<time>${_time(p.time)}</time>');
    final hr = p.hr;
    if (hr != null) {
      b.write(
        '<extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>$hr</gpxtpx:hr>'
        '</gpxtpx:TrackPointExtension></extensions>',
      );
    }
    b.writeln('</trkpt>');
  }
  b
    ..writeln('    </trkseg>')
    ..writeln('  </trk>')
    ..writeln('</gpx>');
  return b.toString();
}

/// Écrit le circuit [c] en GPX 1.1 sous le nom [name] : un tracé sans heures, qu'une montre ou
/// une autre application lit comme un parcours à suivre.
String circuitToGpx(Circuit c, String name) {
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<gpx version="1.1" creator="Sillage" xmlns="http://www.topografix.com/GPX/1/1">')
    ..writeln('  <trk>')
    ..writeln('    <name>${escapeXml(name)}</name>')
    ..writeln('    <type>${_gpxType(c.kind.sport)}</type>')
    ..writeln('    <trkseg>');
  for (final p in c.points) {
    b.write('      <trkpt lat="${_num(p.lat)}" lon="${_num(p.lon)}">');
    if (p.ele case final ele?) b.write('<ele>${_num(ele)}</ele>');
    b.writeln('</trkpt>');
  }
  b.writeln('    </trkseg>\n  </trk>\n</gpx>');
  return b.toString();
}

String _gpxType(Sport s) => switch (s) {
  Sport.run => 'running',
  Sport.ride => 'cycling',
  Sport.walk => 'walking',
  Sport.hike => 'hiking',
  Sport.other => 'other',
};

/// Nombre au plus court qui se relit à l'identique, sans exposant (12 décimales au-delà).
String _num(double v) {
  final s = v.toString();
  return s.contains('e') ? v.toStringAsFixed(12) : s;
}

String _time(DateTime t) {
  final u = t.toUtc();
  final base = u.toIso8601String().substring(0, 19);
  final ms = u.millisecond;
  return ms == 0 ? '${base}Z' : '$base.${ms.toString().padLeft(3, '0')}Z';
}
