/// Mise en page du détail : carte pleine largeur qui se replie en barre de titre, nom, chiffres
/// clés, puis toutes les statistiques en liste.
library;

import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/map_button.dart';
import 'activity_detail_data.dart';
import 'activity_text.dart';
import 'detail_sections.dart';
import 'speed_track.dart';
import 'stat_sections.dart';
import 'track_map.dart';

/// Page du détail de [detail].
class DetailPage extends StatefulWidget {
  /// Crée la page ; [menu] : bouton des actions, posé sur la carte.
  const DetailPage({
    super.key,
    required this.detail,
    required this.menu,
    this.onOpenSegment,
    this.mapTiles = true,
  });

  /// Sortie affichée.
  final ActivityDetail detail;

  /// Bouton des actions.
  final Widget menu;

  /// Ouvre l'écran d'un segment ; null : passages non touchables.
  final ValueChanged<String>? onOpenSegment;

  /// Charger les tuiles de carte.
  final bool mapTiles;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  final _scroll = ScrollController();

  /// Vrai quand la carte est repliée : le nom passe dans la barre.
  final _folded = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _folded.value = _scroll.offset > _foldAt);
  }

  static const _foldAt = SillageSizes.heroMap - kToolbarHeight;

  @override
  void dispose() {
    _scroll.dispose();
    _folded.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final d = widget.detail;
    final a = d.activity;
    final title = a.name.isEmpty ? sportLabel(t, a.sport) : a.name;
    final statusBar = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          ValueListenableBuilder(
            valueListenable: _folded,
            builder: (context, folded, map) => SliverAppBar(
              pinned: true,
              expandedHeight: SillageSizes.heroMap - statusBar,
              systemOverlayStyle: folded ? null : overMapStyle,
              leadingWidth: SillageSizes.mapButton + SillageSizes.page,
              leading: Align(alignment: Alignment.centerRight, child: MapButton.back(context)),
              title: folded ? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis) : null,
              actions: [
                MapDisc(child: widget.menu),
                const SizedBox(width: SillageSizes.page),
              ],
              flexibleSpace: FlexibleSpaceBar(background: map),
            ),
            child: TrackMap(
              points: a.points,
              levels: d.insights.levels,
              radius: 0,
              padding: EdgeInsets.fromLTRB(
                SillageSizes.gapLarge,
                statusBar + SillageSizes.mapButton + SillageSizes.gap,
                SillageSizes.gapLarge,
                SillageSizes.gapLarge,
              ),
              tiles: widget.mapTiles,
            ),
          ),
          SliverSafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(
              SillageSizes.page,
              SillageSizes.gap,
              SillageSizes.page,
              SillageSizes.gapLarge * 1.5,
            ),
            sliver: SliverList.list(
              children: [
                if (d.insights.speedRange case final range?)
                  SpeedLegend(range: range, sport: a.sport),
                const SizedBox(height: SillageSizes.page),
                Text(
                  title,
                  style: displayStyle(SillageSizes.title, colors.ink).copyWith(height: 1.1),
                ),
                const SizedBox(height: SillageSizes.gap * 0.75),
                Row(
                  children: [
                    Icon(sportIcon(a.sport), size: SillageSizes.chipIcon, color: colors.muted),
                    const SizedBox(width: SillageSizes.gap * 0.75),
                    Expanded(
                      child: Text(
                        '${sportLabel(t, a.sport)} · ${detailDate(t, a.start)}',
                        style: text.bodyMedium?.copyWith(color: colors.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: SillageSizes.gapLarge),
                KeyFigures(stats: d.stats, sport: a.sport, watch: a.watch, insights: d.insights),
                ...statSections(context, d, onOpenSegment: widget.onOpenSegment),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
