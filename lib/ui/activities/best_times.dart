/// Meilleurs temps de la sortie ; les records battus y portent une médaille.
library;

import 'package:flutter/material.dart';

import '../format.dart';
import '../l10n/app_text.dart';
import '../tokens.dart';
import 'activity_detail_data.dart';
import 'activity_text.dart';
import 'detail_sections.dart';

/// Une ligne par distance atteinte : son meilleur temps, puis le record qu'il bat (médaille et
/// temps d'avant) ou, sinon, son rang parmi les sorties du sport.
List<Widget> bestTimeLines(AppText t, ActivityDetail d) => divided([
  for (final target in d.stats.bestEfforts.keys.toList()..sort())
    _BestTime(
      distance: recordTargetLabel(t, target),
      time: formatSeconds(d.stats.bestEfforts[target]!),
      record: d.records.containsKey(target),
      note: switch ((d.records[target], d.ranks[target])) {
        ((_, null), _) => t.activityRecordFirst,
        ((_, final before?), _) => t.activityRecordBefore(formatSeconds(before)),
        (null, (final rank, final count)) => t.activitySegmentRank(rank, count),
        _ => '',
      },
    ),
]);

class _BestTime extends StatelessWidget {
  const _BestTime({
    required this.distance,
    required this.time,
    required this.note,
    required this.record,
  });

  final String distance, time, note;
  final bool record;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: SillageSizes.row),
      child: Row(
        children: [
          Expanded(
            child: Text(
              distance,
              style: text.bodyLarge?.copyWith(color: colors.ink, fontWeight: FontWeight.w500),
            ),
          ),
          Text(
            note,
            style: text.bodySmall?.copyWith(fontSize: SillageSizes.unitMin, color: colors.muted),
          ),
          SizedBox(
            width: SillageSizes.blockTitle + SillageSizes.gap * 2,
            child: record
                ? Icon(
                    Icons.military_tech_outlined,
                    size: SillageSizes.blockTitle,
                    color: colors.track,
                    semanticLabel: AppText.of(context).activityRecordsBroken(1),
                  )
                : null,
          ),
          // Même largeur pour tous les temps : la médaille et l'ancien temps restent alignés.
          SizedBox(
            width: scaler.scale(SillageSizes.timeColumn),
            child: Text(
              time,
              textAlign: TextAlign.end,
              style: figureStyle.copyWith(fontSize: text.titleMedium?.fontSize, color: colors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
