/// Tableau des kilomètres : allure (ou vitesse), barre relative, écart d'altitude.
library;

import 'package:flutter/material.dart' hide Split;

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../tokens.dart';
import 'activity_text.dart';
import 'speed_track.dart';

/// Un rang par kilomètre (`ActivityStats.splits`), le dernier partiel.
///
/// Allure = temps de déplacement du kilomètre / sa longueur ; barre = vitesse du kilomètre
/// rapportée au plus rapide ; dénivelé = altitude d'arrivée − altitude de départ (GPS), « – »
/// sans altitude.
class SplitsTable extends StatelessWidget {
  /// Crée le tableau.
  const SplitsTable({
    super.key,
    required this.splits,
    required this.sport,
    this.hr = const [],
    this.range,
  });

  /// Kilomètres.
  final List<Split> splits;

  /// Sport (allure ou vitesse).
  final Sport sport;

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
    final head = text.labelMedium?.copyWith(color: colors.muted);
    final cell = figureStyle.copyWith(fontSize: text.bodyMedium?.fontSize, color: colors.ink);
    final fastest = splits.fold(0.0, (m, s) => _speed(s) > m ? _speed(s) : m);
    TableRow row(List<Widget> cells) => TableRow(
      children: [
        for (final c in cells)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: SillageSizes.gap / 2),
            child: c,
          ),
      ],
    );
    return Table(
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: IntrinsicColumnWidth(),
        2: FlexColumnWidth(),
        3: IntrinsicColumnWidth(),
        4: IntrinsicColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        row([
          Text(t.activitySplitsKm, style: head),
          Text(speedOrPaceLabel(t, sport), style: head),
          const SizedBox.shrink(),
          Text(t.activitySplitsElevation, style: head, textAlign: TextAlign.end),
          if (hr.isNotEmpty) Text(t.activitySplitsHr, style: head, textAlign: TextAlign.end),
        ]),
        for (final (i, s) in splits.indexed)
          row([
            Padding(
              padding: const EdgeInsets.only(right: SillageSizes.gapLarge),
              child: Text(s.meters >= 999.5 ? '${s.index}' : formatKm(s.meters), style: cell),
            ),
            Padding(
              padding: const EdgeInsets.only(right: SillageSizes.gap * 1.5),
              child: Text(
                '${speedOrPace(sport, _speed(s))} ${speedOrPaceUnit(t, sport)}',
                style: cell,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              // Sans vitesse connue (kilomètre de temps nul), pas de barre (relecture S4 4.5).
              child: FractionallySizedBox(
                widthFactor: fastest > 0 && _speed(s) > 0
                    ? (_speed(s) / fastest).clamp(0.02, 1.0)
                    : 0,
                child: Container(
                  height: SillageSizes.splitBar,
                  decoration: BoxDecoration(
                    color: range == null ? colors.primary : speedColorIn(range!, _speed(s)),
                    borderRadius: BorderRadius.circular(SillageSizes.splitBar / 2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: SillageSizes.gap * 1.5),
              child: Text(_delta(s.eleDelta, t), style: cell, textAlign: TextAlign.end),
            ),
            if (hr.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: SillageSizes.gap * 1.5),
                child: Text(
                  '${hr.elementAtOrNull(i) ?? unknownValue}',
                  style: cell,
                  textAlign: TextAlign.end,
                ),
              ),
          ]),
      ],
    );
  }

  static String _delta(double? d, AppText t) {
    if (d == null) return unknownValue;
    final m = d.round();
    return '${m > 0 ? '+' : (m < 0 ? '−' : '')}${formatMeters(m.abs().toDouble())} ${t.unitMeters}';
  }
}
