/// Détail d'une activité : carte, chiffres clés, records, segments ; kilomètres, courbes et
/// autres chiffres repliés. Menu : renommer, exporter en GPX, créer un segment, supprimer.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../error_text.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/empty_state.dart';
import '../widgets/guarded.dart';
import 'activity_actions.dart';
import 'activity_detail_data.dart';
import 'activity_text.dart';
import 'detail_sections.dart';
import 'segment_create_screen.dart';
import 'splits_table.dart';
import 'track_map.dart';

enum _Action { rename, export, save, segment, delete }

/// Détail de l'activité [activityId], relu quand les activités ou les segments changent.
class ActivityDetailScreen extends StatefulWidget {
  /// Crée l'écran.
  const ActivityDetailScreen({
    super.key,
    required this.activityId,
    this.mapTiles = true,
    this.onOpenSegment,
    this.shareGpx = shareGpxFile,
  });

  /// Activité affichée.
  final String activityId;

  /// Charger les tuiles de carte.
  final bool mapTiles;

  /// Ouvre l'écran d'un segment (lot S3b) ; null : passages non touchables.
  final ValueChanged<String>? onOpenSegment;

  /// Partage ou enregistrement du fichier GPX.
  final GpxShare shareGpx;

  @override
  State<ActivityDetailScreen> createState() => _ActivityDetailScreenState();
}

class _ActivityDetailScreenState extends State<ActivityDetailScreen> {
  final List<StreamSubscription<void>> _subscriptions = [];
  late AppServices _services;
  ActivityDetail? _detail;
  bool _loaded = false, _unreadable = false;
  int _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _services = SillageScope.of(context);
    if (_subscriptions.isNotEmpty) return;
    _subscriptions
      ..add(_services.activities.changes.listen((_) => unawaited(_load())))
      ..add(_services.segments.changes.listen((_) => unawaited(_load())));
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    ActivityDetail? detail;
    var unreadable = false;
    try {
      detail = await loadActivityDetail(_services, widget.activityId);
    } on Object catch (e, s) {
      // Tracé abîmé ou absent (relecture S4 5.4) : message et Supprimer, pas un écran vide.
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s));
      unreadable = true;
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _detail = detail;
      _unreadable = unreadable;
      _loaded = true;
    });
  }

  Future<void> _deleteUnreadable() async {
    final services = _services;
    if (!await confirmActivityDelete(context) || !mounted) return;
    Navigator.of(context).pop();
    await services.activities.delete(widget.activityId);
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _act(_Action action, ActivityDetail d) async {
    final t = AppText.of(context);
    final services = _services;
    final a = d.activity;
    switch (action) {
      case _Action.rename:
        final name = await askActivityName(context, a.name);
        if (name != null && name != a.name) await services.activities.rename(a.id, name);
      case _Action.export || _Action.save:
        try {
          final saved = await widget.shareGpx(a, save: action == _Action.save);
          if (action == _Action.save && saved && mounted) _message(t.activityGpxSaved);
        } on Object catch (e) {
          if (mounted) _message(t.activityExportError(errorText(t, e)));
        }
      case _Action.segment:
        final done = await Navigator.of(context).push<SegmentCreated>(
          MaterialPageRoute(
            builder: (_) => SegmentCreateScreen(activity: a, mapTiles: widget.mapTiles),
          ),
        );
        if (done != null && mounted) _message(t.segmentCreateDone(done.name, done.efforts));
      case _Action.delete:
        if (!await confirmActivityDelete(context) || !mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        await services.activities.delete(a.id);
        messenger.showSnackBar(SnackBar(content: Text(t.activityDeleted(a.name))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final d = _detail;
    if (!_loaded) return Scaffold(appBar: AppBar());
    if (_unreadable) {
      return Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              tooltip: t.activityDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => runGuarded(context, _deleteUnreadable),
            ),
          ],
        ),
        body: EmptyState(
          icon: Icons.report_outlined,
          title: t.activityUnreadable,
          body: t.activityUnreadableBody,
        ),
      );
    }
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(icon: Icons.route_outlined, title: t.activityGone, body: ''),
      );
    }
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final a = d.activity, s = d.stats;
    final title = a.name.isEmpty ? sportLabel(t, a.sport) : a.name;
    Widget folded(String title, List<Widget> children) => ExpansionTile(
      title: Text(
        title,
        style: text.titleSmall?.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
      ),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: SillageSizes.gap * 2),
      shape: const Border(),
      collapsedShape: const Border(),
      children: children,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<_Action>(
            tooltip: t.activityMenu,
            onSelected: (action) => runGuarded(context, () => _act(action, d)),
            itemBuilder: (_) => [
              PopupMenuItem(value: _Action.rename, child: Text(t.activityRename)),
              PopupMenuItem(value: _Action.export, child: Text(t.activityExport)),
              PopupMenuItem(value: _Action.save, child: Text(t.activitySaveGpx)),
              PopupMenuItem(value: _Action.segment, child: Text(t.activityCreateSegment)),
              PopupMenuItem(
                value: _Action.delete,
                child: Text(t.activityDelete, style: TextStyle(color: colors.alert)),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          SillageSizes.page,
          0,
          SillageSizes.page,
          SillageSizes.gapLarge,
        ),
        children: [
          SizedBox(
            height: SillageSizes.detailMap,
            child: TrackMap(points: a.points, tiles: widget.mapTiles),
          ),
          const SizedBox(height: SillageSizes.gap * 1.5),
          Row(
            children: [
              Icon(sportIcon(a.sport), size: SillageSizes.chipIcon, color: colors.muted),
              const SizedBox(width: SillageSizes.gap),
              Expanded(
                child: Text(
                  '${sportLabel(t, a.sport)} · ${detailDate(t, a.start)}',
                  style: text.bodyMedium?.copyWith(color: colors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: SillageSizes.gapLarge),
          KeyFigures(stats: s, sport: a.sport),
          if (d.records.isNotEmpty) ...[
            SectionTitle(t.activityRecordsTitle),
            ...recordLines(t, d.records),
          ],
          if (d.efforts.isNotEmpty) ...[
            SectionTitle(t.activitySegmentsTitle),
            ...effortLines(t, d.efforts, widget.onOpenSegment),
          ],
          const SizedBox(height: SillageSizes.gap),
          const Divider(),
          if (s.splits.isNotEmpty)
            folded(t.activitySplitsTitle, [SplitsTable(splits: s.splits, sport: a.sport)]),
          folded(t.activityChartsTitle, [ChartsBlock(stats: s, sport: a.sport)]),
          folded(t.activityMoreTitle, moreLines(t, a, s)),
        ],
      ),
    );
  }
}
