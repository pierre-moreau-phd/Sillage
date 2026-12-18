/// Tableau des kilomètres : allure (ou vitesse), écart à la moyenne, altitude, cardio.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart' hide Split;

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_text.dart';
import 'insight_sections.dart' show SectionNote;
import 'speed_track.dart';

/// Un rang par kilomètre (`ActivityStats.splits`), le dernier partiel.
///
/// Allure = temps de déplacement du kilomètre / sa longueur ; barre = écart à l'allure moyenne de
/// la sortie ([splitGaps]), à droite si le kilomètre est plus rapide ; dénivelé = altitude
/// d'arrivée − altitude de départ (GPS), « – » sans altitude.
class SplitsTable extends StatelessWidget {
  /// Crée le tableau.
  const SplitsTable({
    super.key,
    required this.splits,
    required this.sport,
    required this.average,
    this.hr = const [],
    this.range,
  });

  /// Kilomètres.
  final List<Split> splits;

  /// Sport (allure ou vitesse).
  final Sport sport;

  /// Vitesse moyenne de la sortie (m/s).
  final double average;

  /// Cardio moyen de chaque kilomètre ; vide : pas de colonne.
  final List<int?> hr;

  /// Échelle de couleur du tracé : chaque barre prend la teinte de son allure sur la carte.
  final (double slow, double fast)? range;

  static double _speed(Split s) => s.seconds > 0 ? s.meters / s.seconds : 0;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final head = text.bodySmall?.copyWith(fontSize: SillageSizes.unitMin, color: colors.muted);
    final cell = figureStyle.copyWith(
      fontSize: text.bodyMedium?.fontSize,
      color: colors.ink,
      fontWeight: FontWeight.w500,
    );
    final gaps = splitGaps([for (final s in splits) _speed(s)], average, pace: !showsSpeed(sport));
    final speeds = range;
    Widget at(Widget child, {double left = 0, double right = 0}) => Padding(
      padding: EdgeInsets.only(left: left, right: right),
      child: child,
    );
    const gap = SillageSizes.gap * 1.5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: IntrinsicColumnWidth(),
            2: FlexColumnWidth(),
            3: IntrinsicColumnWidth(),
            4: IntrinsicColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                Text(t.activitySplitsKm, style: head),
                Text(speedOrPaceLabel(t, sport), style: head),
                at(
                  left: SillageSizes.gap,
                  Text(t.activitySplitsBars, style: head, textAlign: TextAlign.center),
                ),
                at(
                  left: gap,
                  Text(t.activitySplitsElevation, style: head, textAlign: TextAlign.end),
                ),
                if (hr.isNotEmpty)
                  at(
                    left: gap,
                    Text(t.activitySplitsHr, style: head, textAlign: TextAlign.end),
                  ),
              ],
            ),
            for (final (i, s) in splits.indexed)
              TableRow(
                children: [
                  at(
                    right: gap,
                    Text(
                      s.meters >= 999.5 ? '${s.index}' : formatKm(s.meters),
                      style: cell.copyWith(color: colors.muted),
                    ),
                  ),
                  Text(
                    speedOrPace(sport, _speed(s)),
                    style: cell.copyWith(fontWeight: FontWeight.w600),
                  ),
                  at(
                    left: gap,
                    _GapBar(
                      gap: gaps[i],
                      color: speeds == null ? colors.primary : speedColorIn(speeds, _speed(s)),
                    ),
                  ),
                  at(
                    left: gap,
                    Text(_delta(s.eleDelta, t), style: cell, textAlign: TextAlign.end),
                  ),
                  if (hr.isNotEmpty)
                    at(
                      left: gap,
                      Text(
                        '${hr.elementAtOrNull(i) ?? unknownValue}',
                        style: cell,
                        textAlign: TextAlign.end,
                      ),
                    ),
                ],
              ),
          ],
        ),
        SectionNote(
          t.activitySplitsNote(showsSpeed(sport) ? 'speed' : 'pace', measure(t, sport, average)),
        ),
      ],
    );
  }

  static String _delta(double? d, AppText t) {
    if (d == null) return unknownValue;
    final m = d.round();
    return '${m > 0 ? '+' : (m < 0 ? '−' : '')}${formatMeters(m.abs().toDouble())} ${t.unitMeters}';
  }
}

/// Écart minimal représenté par une demi-barre entière : 10 s/km, ou 1 km/h. Des kilomètres
/// presque égaux ne paraissent pas irréguliers.
const double minPaceGap = 10, minSpeedGap = 1 / 3.6;

/// Place de chaque vitesse de [speeds] (m/s) autour de [average], de −1 (la plus lente) à 1 (la
/// plus rapide) : écart d'allure (s/km) si [pace], sinon de vitesse, sur le plus grand écart de la
/// sortie. Null pour un kilomètre sans vitesse.
List<double?> splitGaps(List<double> speeds, double average, {required bool pace}) {
  double? gap(double v) {
    if (v <= 0 || average <= 0) return null;
    return pace ? 1000 / average - 1000 / v : v - average;
  }

  final gaps = [for (final v in speeds) gap(v)];
  final top = gaps.fold(pace ? minPaceGap : minSpeedGap, (m, g) => math.max(m, (g ?? 0).abs()));
  return [for (final g in gaps) g == null ? null : g / top];
}

/// Barre d'un kilomètre, à gauche (plus lent) ou à droite (plus rapide) du trait de la moyenne.
class _GapBar extends StatelessWidget {
  const _GapBar({required this.gap, required this.color});

  final double? gap;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(double.infinity, MediaQuery.textScalerOf(context).scale(SillageSizes.splitRow)),
    painter: _GapPainter(gap ?? 0, color, SillageColors.of(context).line),
  );
}

class _GapPainter extends CustomPainter {
  const _GapPainter(this.gap, this.color, this.axis);

  final double gap;
  final Color color, axis;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.width / 2;
    final end = middle + gap * middle;
    const round = Radius.circular(SillageSizes.splitBar / 2);
    final faster = gap > 0;
    canvas
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            math.min(middle, end),
            (size.height - SillageSizes.splitBar) / 2,
            math.max(middle, end),
            (size.height + SillageSizes.splitBar) / 2,
          ),
          topLeft: faster ? Radius.zero : round,
          bottomLeft: faster ? Radius.zero : round,
          topRight: faster ? round : Radius.zero,
          bottomRight: faster ? round : Radius.zero,
        ),
        Paint()..color = color,
      )
      ..drawRect(
        Rect.fromLTWH(middle - SillageSizes.chartGrid / 2, 0, SillageSizes.chartGrid, size.height),
        Paint()..color = axis,
      );
  }

  @override
  bool shouldRepaint(_GapPainter old) => old.gap != gap || old.color != color || old.axis != axis;
}
