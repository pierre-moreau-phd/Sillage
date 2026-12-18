/// Statistiques du détail, en liste, de la plus consultée à la plus technique ; un bloc sans
/// donnée n'apparaît pas.
library;

import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_detail_data.dart';
import 'charts_block.dart';
import 'detail_sections.dart';
import 'insight_sections.dart';
import 'speed_track.dart';
import 'splits_table.dart';

/// Statistiques de [d] : un titre, puis ses lignes, pour chaque bloc.
List<Widget> statSections(BuildContext context, ActivityDetail d) {
  final t = AppText.of(context);
  final colors = SillageColors.of(context);
  final (a, s, i) = (d.activity, d.stats, d.insights);
  final watch = a.watch;
  final zones = watch?.hrZoneSeconds ?? const <double>[];
  final bands = speedBandBars(i, a.sport);
  final fromWatch = watch == null ? const <Widget>[] : watchLines(t, watch, a, s);
  final sections = <(String, List<Widget>)>[
    if (s.splits.isNotEmpty)
      (
        t.activitySplitsTitle,
        [SplitsTable(splits: s.splits, sport: a.sport, hr: i.splitHr, range: i.speedRange)],
      ),
    (t.activityChartsTitle, [ChartsBlock(stats: s, sport: a.sport, insights: i)]),
    if (zones.isNotEmpty)
      (
        t.activityZonesTitle,
        [
          BandBars(
            bands: [
              for (final (k, seconds) in zones.indexed)
                (
                  t.activityZone(k + 1, watch!.hrZoneBounds[k], watch.hrZoneBounds[k + 1]),
                  seconds,
                  colors.primary,
                ),
            ],
            note: t.activityZonesNote,
          ),
        ],
      ),
    if (bands.isNotEmpty)
      (
        showsSpeed(a.sport) ? t.activitySpeedBandsTitle : t.activityPaceBandsTitle,
        [
          BandBars(
            bands: bands,
            note: t.activityBandsNote(showsSpeed(a.sport) ? t.unitKmh : 'min${t.unitPace}'),
          ),
        ],
      ),
    if (s.bestEfforts.isNotEmpty) (t.activityEffortsTitle, bestEffortLines(t, d)),
    if (d.comparison case final c?) (t.activityCompareTitle, comparisonLines(t, d, c)),
    if (fromWatch.isNotEmpty) (t.activityWatchTitle, fromWatch),
    (t.activityMoreTitle, moreLines(t, a, s, i)),
  ];
  return [
    for (final (title, children) in sections) ...[SectionTitle(title), ...children],
  ];
}
