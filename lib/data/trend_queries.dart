/// Lectures légères pour les tendances et les comparaisons : aucune ne charge un tracé.
library;

import '../domain/domain.dart';
import 'activity_repository.dart';
import 'rows.dart';

/// Tendances des activités rangées.
extension TrendQueries on ActivityRepository {
  /// Un point par activité, de la plus ancienne à la plus récente.
  Future<List<TrendPoint>> trends() async {
    final rows = await store.db.query(
      'activities',
      columns: const [
        'id', 'sport', 'start', 'distance', 'avg_speed', 'avg_hr', 'avg_cadence', 'watch', //
      ],
      orderBy: 'start, id',
    );
    return [for (final r in rows) _trendPoint(r)];
  }
}

TrendPoint _trendPoint(Map<String, Object?> r) {
  final watch = watchFromRow(r);
  return TrendPoint(
    id: r['id']! as String,
    sport: Sport.values.byName(r['sport']! as String),
    start: fromMillis(r['start']),
    distance: (r['distance']! as num).toDouble(),
    avgSpeed: (r['avg_speed']! as num).toDouble(),
    avgHr: r['avg_hr'] as int?,
    avgCadence: r['avg_cadence'] as int?,
    vo2max: watch?.vo2max,
    trainingLoad: watch?.trainingLoad,
  );
}
