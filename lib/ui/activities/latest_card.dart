/// Carte de la dernière sortie, en tête de la liste.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../services.dart';
import '../tokens.dart';
import 'activity_tile.dart';
import 'track_map.dart';

/// Tracé de la dernière sortie, coloré selon la vitesse, puis nom, chiffres et distance.
///
/// Seule sortie de la liste dont le tracé complet est lu. Tracé illisible : les chiffres seuls.
class LatestCard extends StatefulWidget {
  /// Crée la carte.
  const LatestCard({super.key, required this.summary, required this.onTap, this.mapTiles = true});

  /// Résumé de la sortie.
  final ActivitySummary summary;

  /// Ouvre le détail.
  final VoidCallback onTap;

  /// Charger les tuiles de carte (faux dans les tests).
  final bool mapTiles;

  @override
  State<LatestCard> createState() => _LatestCardState();
}

class _LatestCardState extends State<LatestCard> with AutomaticKeepAliveClientMixin {
  (Activity, ActivityInsights)? _track;
  bool _started = false, _failed = false;
  int _generation = 0;

  @override
  bool get wantKeepAlive => true; // la carte ne se recharge pas à chaque défilement

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  @override
  void didUpdateWidget(LatestCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final (a, b) = (oldWidget.summary, widget.summary);
    // Un nouveau nom ne change pas le tracé ; une relecture de la montre, oui.
    if ((a.id, a.distance, a.moving) != (b.id, b.distance, b.moving)) unawaited(_load());
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final activities = SillageScope.of(context).activities;
    (Activity, ActivityInsights)? track;
    try {
      final a = await activities.load(widget.summary.id);
      if (a != null && a.points.isNotEmpty) track = (a, await activities.insights(a));
    } on Object {
      track = null; // le détail dit que le tracé est illisible, et propose de supprimer
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _track = track;
      _failed = track == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = SillageColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(SillageSizes.cardRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Column(
            children: [
              if (!_failed)
                SizedBox(
                  height: SillageSizes.latestMap,
                  width: double.infinity,
                  child: switch (_track) {
                    (final a, final insights) => IgnorePointer(
                      child: TrackMap(
                        key: ValueKey((a.id, a.points.length)),
                        points: a.points,
                        levels: insights.levels,
                        radius: 0,
                        tiles: widget.mapTiles,
                      ),
                    ),
                    null => ColoredBox(color: colors.line),
                  },
                ),
              Padding(
                padding: const EdgeInsets.all(SillageSizes.page),
                child: Row(
                  children: [
                    Expanded(child: ActivityCaption(summary: widget.summary, large: true)),
                    const SizedBox(width: SillageSizes.gap),
                    ValueText(
                      value: formatKm(widget.summary.distance),
                      unit: AppText.of(context).unitKm,
                      size: SillageSizes.figure,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
