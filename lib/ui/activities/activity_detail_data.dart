/// Ce que le détail d'une activité affiche, lu en une fois.
library;

import '../../data/effort_history.dart';
import '../../data/trend_queries.dart';
import '../../domain/domain.dart';
import '../services.dart';

/// Passage de l'activité sur un segment, avec son rang parmi tous les passages du segment.
class EffortLine {
  /// Crée une ligne.
  const EffortLine({
    required this.segmentId,
    required this.name,
    required this.seconds,
    required this.rank,
    required this.count,
  });

  /// Segment.
  final String segmentId;

  /// Nom du segment.
  final String name;

  /// Temps du passage (s), pauses comprises (règle du domaine).
  final double seconds;

  /// Rang (1 = le plus rapide), dans l'ordre de `SegmentRepository.efforts`.
  final int rank;

  /// Nombre de passages sur ce segment, toutes activités.
  final int count;
}

/// Activité, statistiques rangées, passages et records battus.
class ActivityDetail {
  /// Crée un détail.
  const ActivityDetail({
    required this.activity,
    required this.stats,
    required this.efforts,
    required this.records,
    required this.insights,
    this.ranks = const {},
    this.comparison,
  });

  /// Activité avec son tracé.
  final Activity activity;

  /// Statistiques rangées à l'enregistrement.
  final ActivityStats stats;

  /// Passages sur les segments, dans l'ordre du temps.
  final List<EffortLine> efforts;

  /// Records battus : distance cible → (temps de la sortie, ancien meilleur temps ou null).
  final Map<int, (double, double?)> records;

  /// Analyse du tracé.
  final ActivityInsights insights;

  /// Rang de la sortie sur chaque distance atteinte : (rang, sorties qui l'ont atteinte).
  final Map<int, (int rank, int count)> ranks;

  /// Place parmi les sorties de distance proche ; null s'il n'y en a pas.
  final Comparison? comparison;
}

/// Lit le détail de [id] ; null si l'activité n'existe plus.
///
/// Records battus : meilleurs temps de cette sortie (`bestEfforts`) plus rapides que ceux de
/// toutes les sorties du même sport parties avant elle (`brokenRecords`).
Future<ActivityDetail?> loadActivityDetail(AppServices services, String id) async {
  final activities = services.activities, segments = services.segments;
  final activity = await activities.load(id);
  final stats = await activities.stats(id);
  if (activity == null || stats == null) return null;

  final lines = <EffortLine>[];
  final ranking = <String, List<SegmentEffort>>{};
  for (final e in await activities.efforts(id)) {
    final segment = await segments.get(e.segmentId);
    if (segment == null) continue;
    final all = ranking[e.segmentId] ??= await segments.efforts(e.segmentId);
    final rank = all.indexWhere((x) => x.activityId == id && x.startIndex == e.startIndex);
    lines.add(
      EffortLine(
        segmentId: segment.id,
        name: segment.name,
        seconds: e.seconds,
        rank: rank + 1,
        count: all.length,
      ),
    );
  }

  final mine = stats.bestEfforts;
  final before = mine.isEmpty
      ? const <int, double>{}
      : await activities.bestEffortsBefore(activity.sport, activity.start);
  final trends = await activities.trends();
  final me = trends.where((p) => p.id == id).firstOrNull;
  return ActivityDetail(
    insights: await activities.insights(activity),
    ranks: mine.isEmpty ? const {} : await activities.bestEffortRanks(activity.sport, id),
    comparison: me == null ? null : compareToSimilar(me, trends),
    activity: activity,
    stats: stats,
    efforts: lines,
    records: {
      for (final MapEntry(key: target, value: previous) in brokenRecords(mine, before).entries)
        target: (mine[target]!, previous),
    },
  );
}
