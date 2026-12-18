/// Courbes du détail, l'une sous l'autre sur le même axe des distances.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_text.dart';
import 'profile_chart.dart';

/// Profil d'altitude puis courbe d'allure (ou de vitesse au vélo), sur le même axe des
/// distances (graduations de même largeur : les deux courbes s'alignent).
///
/// Allure = 1000 / vitesse moyenne sur environ 30 s ([smoothByDistance], annoncé au-dessus de
/// la courbe) ; sous le seuil de pause automatique du sport, la courbe s'interrompt (à l'arrêt,
/// l'allure n'a pas de sens).
class ChartsBlock extends StatelessWidget {
  /// Crée le bloc.
  const ChartsBlock({super.key, required this.stats, required this.sport, this.insights});

  /// Statistiques (profils).
  final ActivityStats stats;

  /// Sport.
  final Sport sport;

  /// Analyse : courbes de cardio, de cadence et de puissance, si la sortie en a.
  final ActivityInsights? insights;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final text = Theme.of(context).textTheme;
    final caption = text.labelMedium?.copyWith(color: SillageColors.of(context).muted);
    final speed = showsSpeed(sport);
    // Moins de 2 points : aucune courbe possible (relecture S4 4.6).
    if (stats.speedProfile.length < 2) return Text(t.activityNoCharts, style: text.bodyMedium);
    final pause = sport.autoPauseSpeed;
    final smoothing = t.activityChartSmoothing(chartSmoothingSeconds);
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
        Text('${speedOrPaceLabel(t, sport)} · $smoothing', style: caption),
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
        for (final (title, points, unit) in [
          (t.activityHrChart, insights?.hrProfile, t.activityHrUnit),
          (
            '${t.activityCadenceChart} · $smoothing',
            insights?.cadenceProfile,
            cadenceUnit(t, sport),
          ),
          ('${t.activityPowerChart} · $smoothing', insights?.powerProfile, t.unitWatts),
        ])
          if (points != null && points.length >= 2) ...[
            const SizedBox(height: SillageSizes.gapLarge),
            Text(title, style: caption),
            const SizedBox(height: SillageSizes.gap),
            ProfileChart(
              points: points,
              formatY: formatMeters,
              unit: unit,
              xUnit: t.unitKm,
              clipOutliers: true,
              minSpan: 10,
            ),
          ],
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
