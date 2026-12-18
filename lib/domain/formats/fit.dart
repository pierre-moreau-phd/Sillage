/// Lecture FIT (format binaire Garmin).
library;

import 'dart:typed_data';

import '../file_error.dart';
import '../models.dart';
import '../sport.dart';
import '../src/fit_decoder.dart';
import '../src/fit_watch.dart';
import '../src/import_guard.dart';
import '../src/track_filter.dart';

/// Lit une activité FIT : messages `record` (position en semicercles, altitude, fréquence
/// cardiaque, horodatage depuis le 31-12-1989 UTC), sport d'après le message `sport` ou
/// `session` (`other` sinon), nom vide.
///
/// Rend une activité de source `fit`, d'identifiant neuf (`newId`), aux points nettoyés
/// (`cleanTrack`). Lève `FileFormatException` si l'en-tête ou un message est invalide
/// (`corrupt`), s'il n'y a aucun point (`noPoints`) ou aucune position (`NoTrackException`).
///
/// Précisions (S1) :
/// - protocole : voir `src/fit_decoder.dart` (en-tête de 12 ou 14 octets, CRC, fichiers
///   enchaînés, types locaux redéfinis, deux boutismes, horodatage compressé, champs
///   développeur ignorés, valeurs invalides omises) ;
/// - `record` (20) : `enhanced_altitude` (78) de préférence à `altitude` (2) ; la vitesse
///   (`speed`, `enhanced_speed`) n'est pas gardée (`TrackPoint` n'en a pas : Sillage la
///   recalcule) ; un point sans position (tapis, salle) est ignoré ;
/// - sport : premier `session` (18), sinon premier `sport` (12) ; sport puis sous-sport ;
/// - pauses : chaque arrêt du chrono (`event` 21, `timer`, type `stop`, `stop_all`…) suivi d'un
///   `start` devient une pause, que l'arrêt soit manuel ou automatique sur la montre (le chrono
///   ne tournait pas) ; les points pendant une pause sont retirés ;
/// - cadence : `cadence` (4) et sa fraction (53), pas par minute des deux pieds à pied, tours par
///   minute à vélo ; puissance : `power` (7) ; chiffres de la montre : `src/fit_watch.dart` ;
/// - distance : `distance` (5, cumulée, en cm) devient `TrackPoint.odometer` si tous les points
///   l'ont et qu'elle ne baisse jamais (S7) ; sinon la distance reste celle du GPS. Les mètres et
///   le chrono d'avant le premier point GPS comptent alors (`WatchData.leadSeconds`) ;
/// - un fichier sans aucune position (sortie sur tapis) est refusé : en V1, une activité Sillage
///   a toujours un tracé (S3c : par une `NoTrackException`).
///
/// [sport], s'il est fourni, prime sur le sport du fichier, pour le nettoyage (plafond de
/// vitesse) comme pour `Activity.sport` (fichier sans type, sport connu par ailleurs).
Activity parseFit(Uint8List bytes, {Sport? sport}) => guardImport(() {
  final messages = decodeFit(bytes);
  Sport? sessionSport, profileSport;
  final records = <FitMessage>[];
  final timer = <(int, int)>[]; // (horodatage, type d'événement)
  for (final m in messages) {
    switch (m.global) {
      case 20:
        records.add(m);
      case 18:
        sessionSport ??= _fitSport(m.number(5), m.number(6));
      case 12:
        profileSport ??= _fitSport(m.number(0), m.number(1));
      case 21:
        final ts = m.number(fitTimestampField), type = m.number(1);
        if (m.number(0) == 0 && ts != null && type != null) timer.add((ts.toInt(), type.toInt()));
    }
  }
  final chosen = sport ?? sessionSport ?? profileSport ?? Sport.other;
  // La montre compte les foulées d'un pied : cadence doublée à pied, telle quelle à vélo.
  final strides = chosen == Sport.ride ? 1 : 2;
  final raw = [for (final m in records) ?_point(m, strides)];
  if (raw.isEmpty && records.isNotEmpty) {
    throw NoTrackException('${records.length} record sans position');
  }
  if (raw.isEmpty) throw const FileFormatException(FileError.noPoints, 'aucun message record');
  final pauses = _pauses(timer);
  var kept = [
    for (final p in raw)
      if (!pauses.any((r) => p.time.isAfter(r.start) && p.time.isBefore(r.end))) p,
  ];
  final measured = _odometerUsable(kept);
  kept = measured ? _afterCatchUp(kept) : [for (final p in kept) p.withoutOdometer()];
  final activity = importedActivity(
    source: ActivitySource.fit,
    sport: chosen,
    name: '',
    raw: kept,
    pauses: pauses,
    watch: readWatchData(messages),
  );
  if (!measured) return activity;
  final began = timer.where((e) => e.$2 == 0).firstOrNull?.$1 ?? _firstStamp(records);
  final lead = began == null ? 0.0 : _lead(_fitTime(began), activity.start, pauses);
  return activity.copyWith(watch: activity.watch!.copyWith(leadSeconds: lead));
});

/// Vrai si chaque point a une distance de la montre et qu'elle ne baisse jamais dans l'ordre du
/// temps (fichiers enchaînés : elle repart de zéro).
bool _odometerUsable(List<TrackPoint> points) {
  var last = 0.0;
  for (final p in sortedByTime(points)) {
    final v = p.odometer;
    if (v == null || v < last) return false;
    last = v;
  }
  return points.isNotEmpty;
}

/// Tracé sans ses premiers points si la montre y rattrape son retard : quand le signal arrive, sa
/// distance peut bondir (76 m en 4 s sur une vraie course), ce qui ferait un faux record. Un pas
/// plus de deux fois plus rapide que la moyenne, dans les 10 premières secondes, est donc rendu au
/// départ d'avant le signal : ses mètres et ses secondes comptent toujours.
List<TrackPoint> _afterCatchUp(List<TrackPoint> points) {
  final track = sortedByTime(points);
  final first = track.first, last = track.last;
  final span = secondsBetween(first.time, last.time);
  if (span <= 20) return track;
  final limit = 2 * (last.odometer! - first.odometer!) / span;
  var cut = 0;
  for (var i = 1; i < track.length && secondsBetween(first.time, track[i].time) <= 10; i++) {
    final dt = secondsBetween(track[i - 1].time, track[i].time);
    if (track[i].odometer! - track[i - 1].odometer! > limit * dt) cut = i;
  }
  return track.sublist(cut);
}

int? _firstStamp(List<FitMessage> records) =>
    records.map((m) => m.number(fitTimestampField)).nonNulls.firstOrNull?.toInt();

/// Secondes de chrono entre le départ [from] et le premier point [to], pauses retirées.
double _lead(DateTime from, DateTime to, List<TimeRange> pauses) {
  var seconds = secondsBetween(from, to);
  for (final p in pauses) {
    final a = p.start.isBefore(from) ? from : p.start, b = p.end.isAfter(to) ? to : p.end;
    if (b.isAfter(a)) seconds -= secondsBetween(a, b);
  }
  return seconds > 0 ? seconds : 0;
}

/// Instant d'un horodatage FIT (secondes depuis le 31-12-1989 00:00 UTC).
DateTime _fitTime(num seconds) =>
    DateTime.utc(1989, 12, 31).add(Duration(microseconds: (seconds * 1e6).round()));

/// Degrés d'une valeur en semicercles (2^31 semicercles = 180°).
double _degrees(num semicircles) => semicircles * (180 / 2147483648);

TrackPoint? _point(FitMessage m, int strides) {
  final ts = m.number(fitTimestampField), lat = m.number(0), lon = m.number(1);
  if (ts == null || lat == null || lon == null) return null;
  final enhanced = m.number(78), plain = m.number(2);
  final ele = enhanced != null ? enhanced / 5 - 500 : (plain != null ? plain / 5 - 500 : null);
  final hr = m.number(3), power = m.number(7), odometer = m.number(5);
  final cadence = ((m.number(4) ?? 0) + (m.number(53) ?? 0) / 128) * strides;
  return TrackPoint(
    time: _fitTime(ts),
    lat: _degrees(lat),
    lon: _degrees(lon),
    ele: ele?.toDouble(),
    hr: hr != null && hr > 0 ? hr.toInt() : null,
    cadence: cadence > 0 ? cadence.round() : null,
    power: power?.toInt(),
    odometer: odometer == null ? null : odometer / 100,
  );
}

/// Pauses : d'un arrêt du chrono au départ suivant.
List<TimeRange> _pauses(List<(int, int)> timer) {
  const stops = {1, 4, 8, 9}; // stop, stop_all, stop_disable, stop_disable_all
  final out = <TimeRange>[];
  int? stoppedAt;
  for (final (ts, type) in timer) {
    if (stops.contains(type)) {
      stoppedAt ??= ts;
    } else if (type == 0 && stoppedAt != null) {
      if (ts > stoppedAt) out.add(TimeRange(_fitTime(stoppedAt), _fitTime(ts)));
      stoppedAt = null;
    }
  }
  return out;
}

/// Sport Sillage d'un couple (sport, sous-sport) du profil FIT ; null si aucun ne parle.
///
/// Sport : running (1) → run ; cycling (2), e_biking (21) → ride ; walking (11) → walk ;
/// mountaineering (16), hiking (17), snowshoeing (35) → hike. Sinon, d'après le sous-sport :
/// vélo (route, VTT, gravel, home trainer…) → ride ; street, trail, track, treadmill,
/// indoor_running → run ; casual, speed, indoor walking → walk.
Sport? _fitSport(num? sport, num? subSport) =>
    switch (sport?.toInt()) {
      1 => Sport.run,
      2 || 21 => Sport.ride,
      11 => Sport.walk,
      16 || 17 || 35 => Sport.hike,
      _ => null,
    } ??
    switch (subSport?.toInt()) {
      5 || 6 || 7 || 8 || 9 || 10 || 11 || 12 || 13 || 29 || 46 || 47 || 48 || 49 => Sport.ride,
      1 || 2 || 3 || 4 || 45 => Sport.run,
      27 || 30 || 31 => Sport.walk,
      _ => null,
    };
