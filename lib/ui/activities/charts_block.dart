/// Courbes du détail, l'une sous l'autre sur le même axe des distances.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_text.dart';
import 'insight_sections.dart' show SectionNote;
import 'profile_chart.dart' show axisBounds;
import 'track_curve.dart';

/// Altitude, allure (ou vitesse au vélo), puis cardio, cadence et puissance si la sortie en a :
/// une couleur par mesure, les mêmes repères de distance de haut en bas.
///
/// Allure = 1000 / vitesse moyenne sur environ une minute ([smoothByDistance], annoncé sous les
/// courbes), pointillé à l'allure moyenne de la sortie ; sous le seuil de pause automatique du
/// sport, la courbe s'interrompt (à l'arrêt, l'allure n'a pas de sens).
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
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final speed = showsSpeed(sport);
    // Moins de 2 points : aucune courbe possible (relecture S4 4.6).
    if (stats.speedProfile.length < 2) return Text(t.activityNoCharts, style: text.bodyMedium);
    final i = insights;
    final average = stats.avgSpeed;
    final curves = [
      if (stats.elevationProfile.length >= 2)
        _Curve(
          t.activityElevationChart,
          colors.relief,
          [for (final (d, e) in stats.elevationProfile) (d, e)],
          formatMeters,
          t.unitMeters,
          minSpan: 10,
          clip: false,
        ),
      _Curve(
        speedOrPaceLabel(t, sport),
        colors.primary,
        [
          for (final (d, v) in smoothByDistance(
            stats.speedProfile,
            chartSmoothingSeconds * average,
            sport.autoPauseSpeed,
          ))
            (d, v == null ? null : (speed ? v : 1000 / v)),
        ],
        speed ? formatKmh : formatPace,
        speedOrPaceUnit(t, sport),
        invert: !speed,
        minSpan: speed ? 1 : 30,
        mark: average <= 0 ? null : (speed ? average : 1000 / average),
      ),
      for (final (title, color, points, unit) in [
        (t.activityHrChart, colors.track, i?.hrProfile, t.activityHrUnit),
        (t.activityCadenceChart, colors.cadence, i?.cadenceProfile, cadenceUnit(t, sport)),
        (t.activityPowerChart, colors.power, i?.powerProfile, t.unitWatts),
      ])
        if (points != null && points.length >= 2)
          _Curve(title, color, points, formatMeters, unit, minSpan: 10),
    ];
    final length = stats.speedProfile.last.$1;
    final watch = [i?.cadenceProfile, i?.powerProfile].any((p) => (p?.length ?? 0) >= 2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (stats.elevationProfile.length < 2)
          Padding(
            padding: const EdgeInsets.only(bottom: SillageSizes.gap),
            child: Text(
              t.activityNoElevation,
              style: text.bodyMedium?.copyWith(color: colors.muted),
            ),
          ),
        CurveStack(
          length: length,
          unit: t.unitKm,
          children: [
            for (final c in curves)
              if (c.bounds case (final lo, final hi)) ...[
                _Caption(
                  title: c.title,
                  color: c.color,
                  range: c.invert
                      ? t.activityRange(c.format(hi), c.format(lo), c.unit)
                      : t.activityRange(c.format(lo), c.format(hi), c.unit),
                ),
                TrackCurve(
                  points: c.points,
                  length: length,
                  bounds: (lo, hi),
                  color: c.color,
                  invert: c.invert,
                  mark: c.mark,
                ),
              ],
          ],
        ),
        SectionNote(
          [
            t.activityCurvesNote(speed ? 'speed' : 'pace', chartSmoothingSeconds),
            if (watch) t.activityCurvesWatchNote(maxSpeedWindowSeconds.round()),
          ].join(' '),
        ),
      ],
    );
  }
}

/// Une mesure à tracer ; [invert] : petites valeurs en haut (allure), [mark] : trait de moyenne,
/// [clip] : axe borné aux 2e et 98e centiles.
class _Curve {
  _Curve(
    this.title,
    this.color,
    this.points,
    this.format,
    this.unit, {
    required this.minSpan,
    this.invert = false,
    this.clip = true,
    this.mark,
  });

  final String title, unit;
  final Color color;
  final List<(double, double?)> points;
  final String Function(double) format;
  final double minSpan;
  final bool invert, clip;
  final double? mark;

  late final (double, double)? bounds = axisBounds(points, minSpan: minSpan, clip: clip);
}

/// Nom de la mesure, dans la couleur de sa courbe, et bornes de l'axe.
class _Caption extends StatelessWidget {
  const _Caption({required this.title, required this.color, required this.range});

  final String title, range;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final style = Theme.of(context).textTheme.bodyMedium;
    // Fond de l'écran sous les textes : les repères verticaux ne les traversent pas.
    Widget masked(Widget child) => ColoredBox(color: colors.background, child: child);
    return Padding(
      padding: const EdgeInsets.only(top: SillageSizes.gap * 1.5, bottom: SillageSizes.gap / 2),
      child: Row(
        children: [
          masked(
            Text(
              '$title ',
              style: style?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: masked(Text(' $range', style: style?.copyWith(color: colors.muted))),
            ),
          ),
        ],
      ),
    );
  }
}

/// Durée visée de la moyenne glissante de la courbe d'allure ou de vitesse (décision 010) : une
/// minute, pour lire les changements d'allure plutôt que le bruit du GPS.
const int chartSmoothingSeconds = 60;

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
