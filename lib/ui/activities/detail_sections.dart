/// Blocs du détail d'une activité : chiffres clés, records, segments, courbes, autres chiffres.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_detail_data.dart';
import 'activity_text.dart';
import 'profile_chart.dart';

/// Distance, durée (déplacement), allure ou vitesse moyenne, D+ (GPS).
class KeyFigures extends StatelessWidget {
  /// Crée les chiffres clés.
  const KeyFigures({super.key, required this.stats, required this.sport});

  /// Statistiques.
  final ActivityStats stats;

  /// Sport.
  final Sport sport;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    const size = SillageSizes.figure;
    Widget pair(Widget a, Widget b) => Row(
      children: [
        Expanded(child: a),
        Expanded(child: b),
      ],
    );
    return Column(
      children: [
        pair(
          Figure(
            label: t.figureDistance,
            value: formatKm(stats.distance),
            unit: t.unitKm,
            size: size,
          ),
          Figure(label: t.figureDuration, value: formatSeconds(stats.moving), unit: '', size: size),
        ),
        const SizedBox(height: SillageSizes.gap * 2),
        pair(
          Figure(
            label: speedOrPaceLabel(t, sport),
            value: speedOrPace(sport, stats.avgSpeed),
            unit: speedOrPaceUnit(t, sport),
            size: size,
          ),
          Figure(
            label: t.figureElevation,
            value: formatMeters(stats.elevationGain),
            unit: t.unitMeters,
            size: size,
          ),
        ),
      ],
    );
  }
}

/// Titre d'un bloc.
class SectionTitle extends StatelessWidget {
  /// Crée le titre.
  const SectionTitle(this.text, {super.key});

  /// Texte.
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SillageSizes.gapLarge, bottom: SillageSizes.gap / 2),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: SillageColors.of(context).ink,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Ligne simple : icône, libellé, valeur à droite, précision en dessous.
class DetailLine extends StatelessWidget {
  /// Crée la ligne.
  const DetailLine({
    super.key,
    this.icon,
    required this.label,
    required this.value,
    this.note,
    this.onTap,
  });

  /// Icône à gauche.
  final IconData? icon;

  /// Libellé.
  final String label;

  /// Valeur (chiffres tabulaires).
  final String value;

  /// Précision discrète sous le libellé.
  final String? note;

  /// Toucher (null : inerte).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: icon == null ? null : Icon(icon, color: colors.primary),
      title: Text(label, style: text.bodyLarge?.copyWith(color: colors.ink)),
      subtitle: note == null
          ? null
          : Text(note!, style: text.bodySmall?.copyWith(color: colors.muted)),
      trailing: Text(
        value,
        style: figureStyle.copyWith(fontSize: text.titleMedium?.fontSize, color: colors.ink),
      ),
      onTap: onTap,
    );
  }
}

/// Records battus par la sortie.
List<Widget> recordLines(AppText t, Map<int, (double, double?)> records) => [
  for (final MapEntry(key: target, value: (seconds, previous)) in records.entries)
    DetailLine(
      icon: Icons.military_tech_outlined,
      label: recordTargetLabel(t, target),
      value: formatSeconds(seconds),
      note: previous == null
          ? t.activityRecordFirst
          : t.activityRecordBefore(formatSeconds(previous)),
    ),
];

/// Passages sur les segments : nom, temps, rang. [onOpen] null : lignes inertes.
List<Widget> effortLines(AppText t, List<EffortLine> efforts, ValueChanged<String>? onOpen) => [
  for (final e in efforts)
    DetailLine(
      icon: Icons.linear_scale,
      label: e.name,
      value: formatSeconds(e.seconds),
      note: e.rank > 0 ? t.activitySegmentRank(e.rank, e.count) : null,
      onTap: onOpen == null ? null : () => onOpen(e.segmentId),
    ),
];

/// Profil d'altitude puis courbe d'allure (ou de vitesse au vélo), sur le même axe des
/// distances (graduations de même largeur : les deux courbes s'alignent).
///
/// Allure = 1000 / vitesse moyenne sur environ 30 s ([smoothByDistance], annoncé au-dessus de
/// la courbe) ; sous le seuil de pause automatique du sport, la courbe s'interrompt (à l'arrêt,
/// l'allure n'a pas de sens).
class ChartsBlock extends StatelessWidget {
  /// Crée le bloc.
  const ChartsBlock({super.key, required this.stats, required this.sport});

  /// Statistiques (profils).
  final ActivityStats stats;

  /// Sport.
  final Sport sport;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final text = Theme.of(context).textTheme;
    final caption = text.labelMedium?.copyWith(color: SillageColors.of(context).muted);
    final speed = showsSpeed(sport);
    // Moins de 2 points : aucune courbe possible (relecture S4 4.6).
    if (stats.speedProfile.length < 2) return Text(t.activityNoCharts, style: text.bodyMedium);
    final pause = sport.autoPauseSpeed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.activityElevationChart, style: caption),
        const SizedBox(height: SillageSizes.gap),
        if (stats.elevationProfile.length < 2)
          Text(t.activityNoElevation, style: text.bodyMedium)
        else
          ProfileChart(
            points: [for (final (d, e) in stats.elevationProfile) (d, e)],
            formatY: formatMeters,
            unit: t.unitMeters,
            xUnit: t.unitKm,
            minSpan: 10,
          ),
        const SizedBox(height: SillageSizes.gapLarge),
        Text(
          '${speedOrPaceLabel(t, sport)} · ${t.activityChartSmoothing(chartSmoothingSeconds)}',
          style: caption,
        ),
        const SizedBox(height: SillageSizes.gap),
        ProfileChart(
          points: [
            for (final (d, v) in smoothByDistance(
              stats.speedProfile,
              chartSmoothingSeconds * stats.avgSpeed,
              pause,
            ))
              (d, v == null ? null : (speed ? v : 1000 / v)),
          ],
          formatY: speed ? formatKmh : formatPace,
          unit: speedOrPaceUnit(t, sport),
          xUnit: t.unitKm,
          invertY: !speed,
          clipOutliers: true,
          minSpan: speed ? 1 : 30,
        ),
      ],
    );
  }
}

/// Durée visée de la moyenne glissante de la courbe d'allure ou de vitesse (décision S5) : celle
/// de la vitesse max (essai S4 m4), pour que le maximum annoncé se lise sur la courbe.
final int chartSmoothingSeconds = maxSpeedWindowSeconds.round();

/// Moyenne glissante de [profile] (distance en m, vitesse en m/s) sur [window] mètres centrés :
/// une allure lisible plutôt que des pics de bruit GPS. Une vitesse sous [minSpeed] (arrêt)
/// reste un trou (null) et n'entre dans aucune moyenne. [window] ≤ 0 : pas de lissage.
List<(double, double?)> smoothByDistance(
  List<(double, double)> profile,
  double window,
  double minSpeed,
) {
  final out = <(double, double?)>[];
  var from = 0, to = 0;
  for (final (d, v) in profile) {
    if (v < minSpeed) {
      out.add((d, null));
      continue;
    }
    while (profile[from].$1 < d - window / 2) {
      from++;
    }
    while (to + 1 < profile.length && profile[to + 1].$1 <= d + window / 2) {
      to++;
    }
    var sum = 0.0, n = 0;
    for (var j = from; j <= to; j++) {
      final w = profile[j].$2;
      if (w >= minSpeed) (sum, n) = (sum + w, n + 1);
    }
    out.add((d, sum / n));
  }
  return out;
}

/// Chiffres secondaires : temps total, vitesse ou allure max, D−, cardio, origine.
List<Widget> moreLines(AppText t, Activity a, ActivityStats s) => [
  DetailLine(label: t.activityElapsed, value: formatSeconds(s.elapsed)),
  if (showsSpeed(a.sport))
    DetailLine(
      label: t.activityMaxSpeed(chartSmoothingSeconds),
      value: '${s.maxSpeed > 0 ? formatKmh(s.maxSpeed) : unknownValue} ${t.unitKmh}',
    )
  else
    DetailLine(
      label: t.activityMaxPace(chartSmoothingSeconds),
      value: '${formatPace(s.maxSpeed > 0 ? 1000 / s.maxSpeed : null)} ${t.unitPace}',
    ),
  DetailLine(
    label: t.activityElevationLoss,
    value: '${formatMeters(s.elevationLoss)} ${t.unitMeters}',
  ),
  if (s.avgHr != null) DetailLine(label: t.activityAvgHr, value: '${s.avgHr} ${t.activityHrUnit}'),
  if (s.maxHr != null) DetailLine(label: t.activityMaxHr, value: '${s.maxHr} ${t.activityHrUnit}'),
  DetailLine(label: t.activitySource(a.source), value: ''),
];
