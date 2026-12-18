/// Statistiques du détail, en liste, de la plus consultée à la plus technique ; un bloc sans
/// donnée n'apparaît pas.
library;

import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_detail_data.dart';
import 'best_times.dart';
import 'charts_block.dart';
import 'detail_sections.dart';
import 'insight_sections.dart';
import 'speed_track.dart';
import 'splits_table.dart';

/// Statistiques de [d] : un titre, puis ses lignes, pour chaque bloc. [onOpenSegment] null :
/// passages sur les segments non touchables.
List<Widget> statSections(
  BuildContext context,
  ActivityDetail d, {
  ValueChanged<String>? onOpenSegment,
}) {
  final t = AppText.of(context);
  final colors = SillageColors.of(context);
  final (a, s, i) = (d.activity, d.stats, d.insights);
  final watch = a.watch;
  final zones = watch?.hrZoneSeconds ?? const <double>[];
  final bands = speedBandBars(i, a.sport);
  final fromWatch = watch == null ? const <Widget>[] : watchLines(t, watch, a, s);
  final records = d.records.length;
  return [
    if (s.bestEfforts.isNotEmpty) ...[
      SectionTitle(
        t.activityEffortsTitle,
        trailing: records == 0 ? null : t.activityRecordsBroken(records),
        highlight: true,
      ),
      ...bestTimeLines(t, d),
      SectionNote(t.recordsElapsed),
    ],
    if (d.efforts.isNotEmpty) ...[
      SectionTitle(t.activitySegmentsTitle),
      ...effortLines(t, d.efforts, onOpenSegment),
    ],
    if (s.splits.isNotEmpty) ...[
      SectionTitle(t.activitySplitsTitle),
      SplitsTable(
        splits: s.splits,
        sport: a.sport,
        average: s.avgSpeed,
        hr: i.splitHr,
        range: i.speedRange,
      ),
    ],
    SectionTitle(t.activityChartsTitle),
    ChartsBlock(stats: s, sport: a.sport, insights: i),
    if (zones.isNotEmpty) ...[
      SectionTitle(t.activityZonesTitle, trailing: t.activityZonesNote),
      BandBars(
        bands: [
          for (final (k, seconds) in zones.indexed)
            (
              t.activityZone(k + 1, watch!.hrZoneBounds[k], watch.hrZoneBounds[k + 1]),
              seconds,
              colors.track,
            ),
        ],
      ),
    ],
    if (bands.isNotEmpty) ...[
      SectionTitle(
        showsSpeed(a.sport) ? t.activitySpeedBandsTitle : t.activityPaceBandsTitle,
        trailing: t.activityBandsNote(showsSpeed(a.sport) ? 'speed' : 'pace'),
      ),
      BandBars(bands: bands),
    ],
    if (d.comparison case final c?) ...[
      SectionTitle(t.activityCompareTitle, trailing: t.activityCompareNote),
      ...comparisonLines(t, d, c),
    ],
    if (fromWatch.isNotEmpty) ...[
      SectionTitle(t.activityWatchTitle),
      ...fromWatch,
      if (a.points.first.odometer != null) SectionNote(t.watchMeasures),
    ],
    SectionTitle(t.activityMoreTitle),
    ...moreLines(t, a, s, i),
    SectionNote(t.activitySource(a.source)),
  ];
}
