/// Menu de l'onglet Progrès : chaque entrée montre déjà son chiffre principal.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/effort_history.dart';
import '../../data/trend_queries.dart';
import '../../domain/domain.dart';
import '../activities/activity_text.dart';
import '../format.dart';
import '../heat/heat_screen.dart';
import '../l10n/app_text.dart';
import '../segments/segments_screen.dart';
import '../services.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/day_watch.dart';
import '../widgets/reload_on_changes.dart';
import '../widgets/shape_paint.dart';
import 'overview_screen.dart';
import 'records_screen.dart';
import 'sport_filter.dart';
import 'trends_screen.dart';

/// Bilan, Tendances, Records, Segments, Carte de chaleur. Les trois premiers parlent d'un seul
/// sport : celui du filtre, sinon le plus pratiqué (son icône le dit alors).
class ProgressMenu extends StatefulWidget {
  /// Crée le menu ; [all] : toutes les sorties, [sport] : filtre de l'onglet (null : tous).
  const ProgressMenu({
    super.key,
    required this.all,
    required this.sport,
    this.mapTiles = true,
    this.clock = DateTime.now,
  });

  /// Toutes les sorties.
  final List<ActivitySummary> all;

  /// Sport du filtre ; null : tous.
  final Sport? sport;

  /// Charger les tuiles des cartes ouvertes d'ici.
  final bool mapTiles;

  /// Heure courante.
  final Clock clock;

  @override
  State<ProgressMenu> createState() => _ProgressMenuState();
}

class _ProgressMenuState extends State<ProgressMenu> with ReloadOnChanges {
  List<TrendPoint> _trends = const [];
  List<PersonalRecord>? _records;
  int? _segments;
  List<List<(double, double)>> _heat = const [];

  @override
  List<Stream<void>> changesOf(AppServices services) => [
    services.activities.changes,
    services.segments.changes,
  ];

  @override
  Future<void> reload() async {
    final services = SillageScope.of(context);
    final trends = await services.activities.trends();
    final records = await services.activities.personalBests();
    final segments = await services.segments.list();
    if (!mounted) return;
    setState(() {
      _trends = trends;
      _records = records;
      _segments = segments.length;
    });
    final shapes = await services.shapes.of([for (final p in trends.reversed) p.id]);
    final area = busiestArea(shapes.values);
    if (!mounted) return;
    setState(() {
      _heat = [
        if (area != null)
          for (final s in area.shapes.take(_heatLines)) s.from(area.lat, area.lon),
      ];
    });
  }

  /// Sorties de la petite courbe ; tracés superposés dans l'aperçu de la carte de chaleur.
  static const _sparkPoints = 12, _heatLines = 40;

  void _open(Widget screen) =>
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)));

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final sport = widget.sport ?? mostFrequentSport(widget.all.map((a) => a.sport));
    final year = widget.clock().toLocal().year;
    final mine = widget.all.where((a) => a.sport == sport);
    final distance = overviewOf(mine, now: widget.clock()).year.distance;
    final speeds = [
      for (final p in _trends)
        if (p.sport == sport && p.avgSpeed > 0) p.avgSpeed,
    ];
    final record = _record(sport);
    final named = widget.sport == null && presentSports(widget.all.map((a) => a.sport)).length > 1;
    final entries = [
      _Entry(
        icon: Icons.functions,
        title: t.overviewTitle,
        strong: '${formatMeters(distance / 1000)} ${t.unitKm}',
        after: t.progressInYear('$year'),
        drawing: named && sport != null
            ? Icon(
                sportIcon(sport),
                size: SillageSizes.chipIcon,
                color: colors.muted,
                semanticLabel: sportLabel(t, sport),
              )
            : null,
        onTap: () =>
            _open(OverviewScreen(sport: sport, mapTiles: widget.mapTiles, clock: widget.clock)),
      ),
      _Entry(
        icon: Icons.show_chart,
        title: t.trendsTitle,
        strong: sport == null || speeds.isEmpty ? '' : measure(t, sport, speeds.last),
        drawing: speeds.length < 2
            ? null
            : CustomPaint(
                size: const Size(SillageSizes.sparkWidth, SillageSizes.sparkHeight),
                painter: _Spark(
                  speeds.sublist(math.max(0, speeds.length - _sparkPoints)),
                  colors.track,
                ),
              ),
        onTap: () => _open(TrendsScreen(sport: sport, clock: widget.clock)),
      ),
      _Entry(
        icon: Icons.emoji_events_outlined,
        title: t.recordsTitle,
        before: record != null
            ? t.progressRecordIn(recordTargetLabel(t, record.target))
            : _records == null
            ? ''
            : t.progressNone,
        strong: record == null ? '' : formatSeconds(record.seconds),
        onTap: () => _open(const RecordsScreen()),
      ),
      _Entry(
        icon: Icons.flag_outlined,
        title: t.segmentsTitle,
        before: _segments == null ? '' : t.progressSegmentCount(_segments!),
        onTap: () => _open(SegmentsScreen(mapTiles: widget.mapTiles)),
      ),
      _Entry(
        icon: Icons.blur_on,
        title: t.heatTitle,
        drawing: _heat.isEmpty
            ? null
            : CustomPaint(
                size: const Size.square(SillageSizes.heatPreview),
                painter: ShapePainter(
                  lines: _heat,
                  color: colors.track.withValues(alpha: SillageOpacity.heatPreview),
                  width: SillageSizes.chartGrid,
                  margin: 2,
                ),
              ),
        onTap: () => _open(HeatScreen(mapTiles: widget.mapTiles)),
      ),
    ];
    return Column(
      children: [
        for (final (i, e) in entries.indexed) ...[
          if (i > 0) const Divider(indent: SillageSizes.page, endIndent: SillageSizes.page),
          e,
        ],
      ],
    );
  }

  /// Record mis en avant : la distance la plus proche de 5 km (20 km à vélo) parmi celles du
  /// sport.
  PersonalRecord? _record(Sport? sport) {
    final wanted = sport == Sport.ride ? 20000 : 5000;
    final mine = [...?_records?.where((r) => r.sport == sport)];
    if (mine.isEmpty) return null;
    return mine.reduce((a, b) => (b.target - wanted).abs() < (a.target - wanted).abs() ? b : a);
  }
}

/// Une entrée : icône, titre, puis un dessin et une valeur ([before] et [after] en gris, [strong]
/// en gras).
class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.title,
    required this.onTap,
    this.before = '',
    this.strong = '',
    this.after = '',
    this.drawing,
  });

  final IconData icon;
  final String title, before, strong, after;
  final Widget? drawing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final value = [before, strong, after].where((s) => s.isNotEmpty);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: SillageSizes.mainButton),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
          child: Row(
            children: [
              Icon(icon, color: colors.primary),
              const SizedBox(width: SillageSizes.gap * 1.75),
              Expanded(
                child: Text(
                  title,
                  style: text.bodyLarge?.copyWith(color: colors.ink, fontWeight: FontWeight.w500),
                ),
              ),
              if (drawing case final drawing?)
                Padding(
                  padding: const EdgeInsets.only(right: SillageSizes.gap),
                  child: drawing,
                ),
              Text.rich(
                TextSpan(
                  children: [
                    for (final (i, part) in value.indexed) ...[
                      if (i > 0) const TextSpan(text: ' '),
                      TextSpan(
                        text: part,
                        style: part == strong
                            ? TextStyle(fontWeight: FontWeight.w600, color: colors.ink)
                            : null,
                      ),
                    ],
                  ],
                ),
                style: text.bodyMedium?.copyWith(color: colors.muted),
              ),
              const SizedBox(width: SillageSizes.gap),
              Icon(Icons.chevron_right, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Petite courbe des dernières vitesses moyennes : plus haut, plus rapide.
class _Spark extends CustomPainter {
  const _Spark(this.speeds, this.color);

  final List<double> speeds;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = speeds.reduce(math.min), hi = speeds.reduce(math.max);
    final area = (Offset.zero & size).deflate(SillageSizes.chartLine);
    final line = [
      for (final (i, v) in speeds.indexed)
        Offset(
          area.left + i / (speeds.length - 1) * area.width,
          hi > lo ? area.bottom - (v - lo) / (hi - lo) * area.height : area.center.dy,
        ),
    ];
    canvas.drawPath(
      Path()..addPolygon(line, false),
      Paint()
        ..color = color
        ..strokeWidth = SillageSizes.chartLine
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Spark old) => old.color != color || !identical(old.speeds, speeds);
}
