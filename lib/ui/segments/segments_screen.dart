import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/empty_state.dart';
import '../widgets/reload_on_changes.dart';
import 'segment_detail_screen.dart';

/// Un segment de la liste : son nombre de passages et son meilleur temps.
typedef _Row = ({Segment segment, int efforts, double? best});

/// Liste des segments (par nom) : sport, longueur, passages, meilleur temps.
class SegmentsScreen extends StatefulWidget {
  /// Crée l'écran ; [mapTiles] faux dans les tests.
  const SegmentsScreen({super.key, this.mapTiles = true});

  /// Charger les tuiles de la carte du détail.
  final bool mapTiles;

  @override
  State<SegmentsScreen> createState() => _SegmentsScreenState();
}

class _SegmentsScreenState extends State<SegmentsScreen> with ReloadOnChanges {
  List<_Row>? _rows;

  @override
  List<Stream<void>> changesOf(AppServices services) => [
    services.segments.changes,
    services.activities.changes,
  ];

  @override
  Future<void> reload() async {
    final segments = SillageScope.of(context).segments;
    final rows = <_Row>[];
    for (final s in await segments.list()) {
      final efforts = await segments.efforts(s.id);
      rows.add((segment: s, efforts: efforts.length, best: efforts.firstOrNull?.seconds));
    }
    if (mounted) setState(() => _rows = rows);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: Text(t.segmentsTitle)),
      body: switch (rows) {
        null => const SizedBox.shrink(),
        [] => EmptyState(
          icon: Icons.flag_outlined,
          title: t.segmentsEmptyTitle,
          body: t.segmentsEmptyBody,
        ),
        _ => ListView.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, i) => _SegmentTile(row: rows[i], mapTiles: widget.mapTiles),
        ),
      },
    );
  }
}

class _SegmentTile extends StatelessWidget {
  const _SegmentTile({required this.row, required this.mapTiles});

  final _Row row;
  final bool mapTiles;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final s = row.segment;
    final best = row.best;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
      leading: Icon(sportIcon(s.sport), color: colors.primary),
      title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        t.segmentsSummary(formatKm(s.length), row.efforts),
        style: TextStyle(color: colors.muted),
      ),
      trailing: Text(
        best == null ? unknownValue : formatSeconds(best),
        style: figureStyle.copyWith(color: colors.ink),
      ),
      onTap: () => unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SegmentDetailScreen(segmentId: s.id, mapTiles: mapTiles),
          ),
        ),
      ),
    );
  }
}
