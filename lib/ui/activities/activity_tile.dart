/// Une ligne de la liste des activités et l'en-tête des totaux de la semaine.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_text.dart';

/// Ligne d'une activité : sport, nom, date, puis distance · durée · allure (ou vitesse).
///
/// Ne lit que le résumé (aucun tracé) : la liste reste légère avec 1 000 activités.
class ActivityTile extends StatelessWidget {
  /// Crée la ligne.
  const ActivityTile({super.key, required this.summary, required this.onTap});

  /// Résumé affiché.
  final ActivitySummary summary;

  /// Ouvre le détail.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final s = summary;
    final figures = [
      '${formatKm(s.distance)} ${t.unitKm}',
      formatSeconds(s.moving),
      '${speedOrPace(s.sport, s.avgSpeed)} ${speedOrPaceUnit(t, s.sport)}',
    ].join('  ·  ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SillageSizes.page,
          vertical: SillageSizes.gap * 1.5,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: SillageSizes.sportBadge / 2,
              backgroundColor: colors.primarySoft,
              child: Icon(
                sportIcon(s.sport),
                color: colors.primary,
                semanticLabel: sportLabel(t, s.sport),
              ),
            ),
            const SizedBox(width: SillageSizes.gap * 1.5),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.name.isEmpty ? sportLabel(t, s.sport) : s.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium?.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(listDate(s.start), style: text.bodySmall?.copyWith(color: colors.muted)),
                  const SizedBox(height: SillageSizes.gap / 2),
                  Text(
                    figures,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: figureStyle.copyWith(
                      fontSize: text.bodyMedium?.fontSize,
                      color: colors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Totaux de la semaine en cours (lundi à dimanche, heure locale), d'après `weeklyTotals`.
///
/// Dénivelé : affiché seulement si au moins une sortie de la semaine en a un (sinon la somme
/// vaudrait 0 sans rien mesurer).
class WeekHeader extends StatelessWidget {
  /// Crée l'en-tête.
  const WeekHeader({super.key, required this.total, required this.hasElevation});

  /// Totaux de la semaine.
  final WeekTotal total;

  /// Vrai si une sortie de la semaine a un dénivelé mesuré.
  final bool hasElevation;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    Widget cell(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelMedium?.copyWith(color: colors.muted)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: figureStyle.copyWith(fontSize: SillageSizes.figureSmall, color: colors.ink),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SillageSizes.page,
        SillageSizes.gap,
        SillageSizes.page,
        SillageSizes.gap,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(SillageSizes.radius),
          border: Border.all(color: colors.line),
        ),
        child: Padding(
          padding: const EdgeInsets.all(SillageSizes.gap * 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${t.activitiesWeekTitle} · ${t.activitiesWeekCount(total.count)}',
                style: text.titleSmall?.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
              ),
              // Semaine sans sortie : le titre suffit (pas de rangée de zéros).
              if (total.count > 0) ...[
                const SizedBox(height: SillageSizes.gap),
                Row(
                  children: [
                    cell(t.figureDistance, '${formatKm(total.distance)} ${t.unitKm}'),
                    cell(t.figureDuration, formatSeconds(total.moving)),
                    if (hasElevation)
                      cell(
                        t.figureElevation,
                        '${formatMeters(total.elevationGain)} ${t.unitMeters}',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
