/// Lignes de la liste des activités : total de la semaine, mois, sortie.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/shape_paint.dart';
import 'activity_text.dart';

/// Ligne d'une activité : forme du tracé, nom et sport, date · durée · allure, distance.
///
/// Ne lit que le résumé et la forme déjà en mémoire : la liste reste légère avec 1 000 activités.
class ActivityTile extends StatelessWidget {
  /// Crée la ligne.
  const ActivityTile({
    super.key,
    required this.summary,
    required this.onTap,
    this.shape,
    this.ready = true,
  });

  /// Résumé affiché.
  final ActivitySummary summary;

  /// Forme du tracé ; null : pas encore lue, ou illisible.
  final TrackShape? shape;

  /// Vrai quand les formes ont été lues.
  final bool ready;

  /// Ouvre le détail.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SillageSizes.page,
        vertical: SillageSizes.gap * 1.25,
      ),
      child: Row(
        children: [
          ShapeThumb(shape: shape, sport: summary.sport, ready: ready),
          const SizedBox(width: SillageSizes.gap * 1.75),
          Expanded(child: ActivityCaption(summary: summary)),
          const SizedBox(width: SillageSizes.gap),
          ValueText(
            value: formatKm(summary.distance),
            unit: AppText.of(context).unitKm,
            size: SillageSizes.figureRow,
          ),
        ],
      ),
    ),
  );
}

/// Nom de la sortie et icône du sport ; dessous, date · durée · allure (ou vitesse).
class ActivityCaption extends StatelessWidget {
  /// Crée la légende ; [large] : pour la carte de la dernière sortie.
  const ActivityCaption({super.key, required this.summary, this.large = false});

  /// Résumé affiché.
  final ActivitySummary summary;

  /// Nom plus gros.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final s = summary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                s.name.isEmpty ? sportLabel(t, s.sport) : s.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (large ? text.titleLarge : text.titleMedium)?.copyWith(
                  fontSize: large ? SillageSizes.blockTitle : null,
                  color: colors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: SillageSizes.gap * 0.75),
            Icon(
              sportIcon(s.sport),
              size: SillageSizes.page,
              color: colors.muted,
              semanticLabel: sportLabel(t, s.sport),
            ),
          ],
        ),
        const SizedBox(height: SillageSizes.gap / 4),
        Text(
          [listDay(s.start), formatSeconds(s.moving), measure(t, s.sport, s.avgSpeed)].join(' · '),
          maxLines: 2, // grands caractères : l'allure passe à la ligne plutôt que d'être coupée
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(fontSize: SillageSizes.unitMin, color: colors.muted),
        ),
      ],
    );
  }
}

/// Titre d'un mois dans la liste.
class MonthHeader extends StatelessWidget {
  /// Crée le titre de [title] (« Décembre »).
  const MonthHeader({super.key, required this.title});

  /// Mois, avec l'année si ce n'est pas celle en cours.
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      SillageSizes.page,
      SillageSizes.page,
      SillageSizes.page,
      SillageSizes.gap / 2,
    ),
    child: Text(
      title,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: SillageColors.of(context).muted,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

/// Totaux de la semaine en cours (lundi à dimanche, heure locale), d'après `weeklyTotals` : la
/// distance en grand, la durée et le dénivelé à droite.
///
/// Dénivelé : affiché seulement si au moins une sortie de la semaine en a un (sinon inconnu),
/// marqué « partiel » si certaines n'en ont pas.
class WeekHeader extends StatelessWidget {
  /// Crée l'en-tête.
  const WeekHeader({super.key, required this.total});

  /// Totaux de la semaine.
  final PeriodTotal total;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    Widget side(String label, String value, [String unit = '']) => Padding(
      padding: const EdgeInsets.only(left: SillageSizes.page),
      child: Figure(label: label, value: value, unit: unit, size: SillageSizes.chipIcon),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SillageSizes.page,
        0,
        SillageSizes.page,
        SillageSizes.page,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${t.activitiesWeekTitle} · ${t.activitiesWeekCount(total.count)}',
            style: text.bodyMedium?.copyWith(color: colors.muted),
          ),
          // Semaine sans sortie : le titre suffit (pas de rangée de zéros).
          if (total.count > 0) ...[
            const SizedBox(height: SillageSizes.gap),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: ValueText(
                    value: formatKm(total.distance),
                    unit: t.unitKm,
                    size: SillageSizes.figureHero,
                  ),
                ),
                side(t.figureDuration, formatSeconds(total.moving)),
                if (total.elevationGain case final gain?)
                  side(
                    total.elevationPartial ? t.figureElevationPartial : t.figureClimb,
                    formatMeters(gain),
                    t.unitMeters,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
