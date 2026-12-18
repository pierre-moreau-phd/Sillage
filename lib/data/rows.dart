/// Conversion entre objets du domaine et lignes SQLite.
library;

import 'dart:convert';

import '../domain/domain.dart';

/// Colonnes lues pour un résumé d'activité.
const summaryColumns = [
  'id',
  'sport',
  'name',
  'start',
  'distance',
  'moving',
  'elevation_gain',
  'avg_speed',
];

/// Instant en ms depuis 1970 UTC.
int toMillis(DateTime time) => time.millisecondsSinceEpoch;

/// Instant UTC depuis des ms.
DateTime fromMillis(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms! as int, isUtc: true);

/// Ligne `activities` de [a] et de ses statistiques [s].
Map<String, Object?> activityRow(Activity a, ActivityStats s, {bool? autoPause}) => {
  'id': a.id,
  'sport': a.sport.name,
  'name': a.name,
  'start': toMillis(a.start),
  'source': a.source,
  'pauses': encodePauses(a.pauses),
  'distance': s.distance,
  'moving': s.moving,
  'elevation_gain': s.elevationGain,
  'avg_speed': s.avgSpeed,
  'point_count': a.points.length,
  'stats': jsonEncode(s.toJson()),
  'auto_pause': autoPause == null ? null : (autoPause ? 1 : 0),
  'watch': a.watch == null ? null : jsonEncode(a.watch!.toJson()),
  'avg_hr': s.avgHr,
  'avg_cadence': averageCadence(a.points),
};

/// Résumé lu d'une ligne `activities` (colonnes [summaryColumns]).
ActivitySummary summaryFromRow(Map<String, Object?> r) => ActivitySummary(
  id: r['id']! as String,
  sport: Sport.values.byName(r['sport']! as String),
  name: r['name']! as String,
  start: fromMillis(r['start']),
  distance: (r['distance']! as num).toDouble(),
  moving: (r['moving']! as num).toDouble(),
  elevationGain: (r['elevation_gain'] as num?)?.toDouble(),
  avgSpeed: (r['avg_speed']! as num).toDouble(),
);

/// Statistiques lues de la colonne `stats`.
ActivityStats statsFromRow(Map<String, Object?> r) =>
    ActivityStats.fromJson(jsonDecode(r['stats']! as String) as Map<String, Object?>);

/// Chiffres de la montre de la colonne `watch` ; null si elle est vide.
WatchData? watchFromRow(Map<String, Object?> r) => switch (r['watch']) {
  final String json => WatchData.fromJson(jsonDecode(json) as Map<String, Object?>),
  _ => null,
};

/// Pauses en JSON `[[débutMs, finMs], …]`.
String encodePauses(List<TimeRange> pauses) => jsonEncode([
  for (final p in pauses) [toMillis(p.start), toMillis(p.end)],
]);

/// Pauses lues d'un JSON écrit par [encodePauses].
List<TimeRange> decodePauses(String json) => [
  for (final p in (jsonDecode(json) as List<Object?>).cast<List<Object?>>())
    TimeRange(fromMillis(p[0]), fromMillis(p[1])),
];

/// Activité reconstruite à partir de sa ligne et de ses points.
Activity activityFromRow(Map<String, Object?> r, List<TrackPoint> points) => Activity(
  id: r['id']! as String,
  sport: Sport.values.byName(r['sport']! as String),
  name: r['name']! as String,
  start: fromMillis(r['start']),
  points: points,
  pauses: decodePauses(r['pauses']! as String),
  source: r['source']! as String,
  watch: watchFromRow(r),
);

/// Ligne `segments`.
Map<String, Object?> segmentRow(Segment s, DateTime created) => {
  'id': s.id,
  'name': s.name,
  'sport': s.sport.name,
  'length': s.length,
  'path': jsonEncode([
    for (final (lat, lon) in s.path) [lat, lon],
  ]),
  'created': toMillis(created),
};

/// Segment lu d'une ligne `segments`.
Segment segmentFromRow(Map<String, Object?> r) => Segment(
  id: r['id']! as String,
  name: r['name']! as String,
  sport: Sport.values.byName(r['sport']! as String),
  length: (r['length']! as num).toDouble(),
  path: [
    for (final p in (jsonDecode(r['path']! as String) as List<Object?>).cast<List<Object?>>())
      ((p[0]! as num).toDouble(), (p[1]! as num).toDouble()),
  ],
);

/// Ligne `segment_efforts`.
Map<String, Object?> effortRow(SegmentEffort e) => {
  'segment_id': e.segmentId,
  'activity_id': e.activityId,
  'start_index': e.startIndex,
  'end_index': e.endIndex,
  'start': toMillis(e.start),
  'seconds': e.seconds,
};

/// Passage lu d'une ligne `segment_efforts`.
SegmentEffort effortFromRow(Map<String, Object?> r) => SegmentEffort(
  segmentId: r['segment_id']! as String,
  activityId: r['activity_id']! as String,
  startIndex: r['start_index']! as int,
  endIndex: r['end_index']! as int,
  start: fromMillis(r['start']),
  seconds: (r['seconds']! as num).toDouble(),
);
