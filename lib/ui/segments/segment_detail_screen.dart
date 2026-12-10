import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/empty_state.dart';
import '../widgets/guarded.dart';
import '../widgets/reload_on_changes.dart';
import 'segment_dialogs.dart';
import 'segment_map.dart';

enum _Action { rename, delete }

/// Détail d'un segment : petite carte, longueur, puis le classement de ses propres passages,
/// du plus rapide au plus lent. Renommer et supprimer par le menu.
class SegmentDetailScreen extends StatefulWidget {
  /// Crée l'écran du segment [segmentId] ; [mapTiles] faux dans les tests.
  const SegmentDetailScreen({super.key, required this.segmentId, this.mapTiles = true});

  /// Identifiant du segment (`Segment.id`, 16 caractères hexadécimaux).
  final String segmentId;

  /// Charger les tuiles de la carte.
  final bool mapTiles;

  @override
  State<SegmentDetailScreen> createState() => _SegmentDetailScreenState();
}

class _SegmentDetailScreenState extends State<SegmentDetailScreen> with ReloadOnChanges {
  bool _loaded = false;
  Segment? _segment;
  List<SegmentEffort> _efforts = const [];
  Map<String, String> _names = const {};

  @override
  List<Stream<void>> changesOf(AppServices services) => [
    services.segments.changes,
    services.activities.changes,
  ];

  @override
  Future<void> reload() async {
    final services = SillageScope.of(context);
    final segment = await services.segments.get(widget.segmentId);
    final efforts = await services.segments.efforts(widget.segmentId);
    final summaries = await services.activities.list();
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _segment = segment;
      _efforts = efforts;
      _names = {for (final s in summaries) s.id: s.name};
    });
  }

  Future<void> _onAction(_Action action, Segment segment) async {
    final segments = SillageScope.of(context).segments;
    switch (action) {
      case _Action.rename:
        final name = await askSegmentName(context, segment.name);
        if (name != null) await segments.rename(segment.id, name);
      case _Action.delete:
        if (!await confirmSegmentDelete(context, _efforts.length)) return;
        await segments.delete(segment.id);
        if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final segment = _segment;
    if (!_loaded) return Scaffold(appBar: AppBar());
    if (segment == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.flag_outlined,
          title: t.segmentsGoneTitle,
          body: t.segmentsGoneBody,
        ),
      );
    }
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(segment.name),
        actions: [
          PopupMenuButton<_Action>(
            tooltip: t.activityMenu, // « Actions », comme le détail d'une sortie (essai S4, m5)
            onSelected: (a) => runGuarded(context, () => _onAction(a, segment)),
            itemBuilder: (_) => [
              PopupMenuItem(value: _Action.rename, child: Text(t.segmentsRename)),
              PopupMenuItem(
                value: _Action.delete,
                child: Text(t.segmentsDelete, style: TextStyle(color: colors.alert)),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(SillageSizes.page),
        children: [
          SizedBox(
            height: SillageSizes.segmentMapHeight,
            child: SegmentMap(path: segment.path, tiles: widget.mapTiles),
          ),
          const SizedBox(height: SillageSizes.gap),
          Text(
            t.segmentsDetailLine(
              sportLabel(t, segment.sport),
              formatKm(segment.length),
              _efforts.length,
            ),
            style: text.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: SillageSizes.gapLarge),
          Text(t.segmentsRanking, style: text.titleMedium?.copyWith(color: colors.ink)),
          if (_efforts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: SillageSizes.gap),
              child: Text(t.segmentsNoEffort, style: TextStyle(color: colors.muted)),
            ),
          for (final (i, e) in _efforts.indexed)
            _EffortTile(
              rank: i + 1,
              effort: e,
              segment: segment,
              activityName: _names[e.activityId],
            ),
        ],
      ),
    );
  }
}

/// Un passage du classement : rang, temps, date et sortie, allure (ou vitesse) sur le segment.
class _EffortTile extends StatelessWidget {
  const _EffortTile({
    required this.rank,
    required this.effort,
    required this.segment,
    required this.activityName,
  });

  final int rank;
  final SegmentEffort effort;
  final Segment segment;
  final String? activityName;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final size = Theme.of(context).textTheme.titleLarge?.fontSize;
    // Allure ou vitesse = longueur du segment / temps du passage (formule annoncée).
    final seconds = effort.seconds;
    final pace = seconds > 0 && segment.length > 0
        ? (showsSpeed(segment.sport)
              ? '${formatKmh(segment.length / seconds)} ${t.unitKmh}'
              : '${formatPace(seconds / (segment.length / 1000))} ${t.unitPace}')
        : unknownValue;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SizedBox(
        width: SillageSizes.figure,
        child: Text(
          '$rank',
          textAlign: TextAlign.center,
          style: figureStyle.copyWith(color: rank == 1 ? colors.primary : colors.muted),
        ),
      ),
      title: Text(formatSeconds(seconds), style: figureStyle.copyWith(fontSize: size)),
      subtitle: Text(
        t.recordsOrigin(effort.start.toLocal(), activityName ?? unknownValue),
        style: TextStyle(color: colors.muted),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(pace, style: figureStyle.copyWith(color: colors.muted)),
    );
  }
}
