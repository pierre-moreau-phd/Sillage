/// Tracé coloré selon la vitesse, relative à la sortie, et sa légende.
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'activity_text.dart';

/// Nombre de teintes du tracé : assez pour paraître continu, assez peu pour regrouper les
/// points voisins en une même ligne.
const int speedSteps = 12;

/// Couleur d'une vitesse relative, de 0 (la plus lente de la sortie) à 1 (la plus rapide).
Color speedColor(double level) {
  const ramp = SillageColors.speedRamp;
  final x = level.clamp(0.0, 1.0) * (ramp.length - 1);
  final i = x.floor().clamp(0, ramp.length - 2);
  return Color.lerp(ramp[i], ramp[i + 1], x - i)!;
}

/// Couleur de la vitesse [speed] (m/s) sur l'échelle [range] de la sortie.
Color speedColorIn((double slow, double fast) range, double speed) =>
    speedColor((speed - range.$1) / (range.$2 - range.$1));

/// Lignes du tracé [line] coloré par [levels] (une valeur par point ; null : à l'arrêt, couleur
/// [stopped]), sur un liseré sombre. Les segments voisins de même teinte font une seule ligne.
List<Polyline> speedLines(List<LatLng> line, List<double?> levels, {required Color stopped}) {
  int? step(int i) => switch (levels.elementAtOrNull(i)) {
    final v? => (v * (speedSteps - 1)).round(),
    null => null,
  };
  Polyline piece(int from, int to, int? tint) => Polyline(
    points: line.sublist(from, to + 1),
    color: tint == null ? stopped : speedColor(tint / (speedSteps - 1)),
    strokeWidth: SillageSizes.speedTrack,
  );
  final out = [
    Polyline(points: line, color: SillageColors.trackCasing, strokeWidth: SillageSizes.trackCasing),
  ];
  var from = 0;
  for (var i = 2; i <= line.length; i++) {
    // Le segment qui finit en i porte la teinte du point i.
    if (i < line.length && step(i) == step(i - 1)) continue;
    out.add(piece(from, i - 1, step(i - 1)));
    from = i - 1;
  }
  return out;
}

/// Légende : de la vitesse (ou allure) la plus lente à la plus rapide de la sortie.
class SpeedLegend extends StatelessWidget {
  /// Crée la légende de l'échelle [range] (`ActivityInsights.speedRange`).
  const SpeedLegend({super.key, required this.range, required this.sport});

  /// Vitesses des deux bouts de l'échelle, en m/s.
  final (double slow, double fast) range;

  /// Sport (allure ou vitesse).
  final Sport sport;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final figure = figureStyle.copyWith(fontSize: text.labelMedium?.fontSize, color: colors.ink);
    final (slow, fast) = range;
    return Column(
      children: [
        Row(
          children: [
            Text(slow > 0 ? speedOrPace(sport, slow) : unknownValue, style: figure),
            const SizedBox(width: SillageSizes.gap),
            Expanded(
              child: Container(
                height: SillageSizes.heatLegendBar,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: SillageColors.speedRamp),
                  borderRadius: BorderRadius.circular(SillageSizes.heatLegendBar / 2),
                ),
              ),
            ),
            const SizedBox(width: SillageSizes.gap),
            Text(measure(t, sport, fast), style: figure),
          ],
        ),
        const SizedBox(height: SillageSizes.gap / 2),
        Text(
          t.activityTrackLegend(showsSpeed(sport) ? 'speed' : 'pace'),
          style: text.labelSmall?.copyWith(color: colors.muted),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// Tranches d'allure ou de vitesse prêtes à afficher, chacune à sa couleur du tracé.
List<(String label, double seconds, Color color)> speedBandBars(ActivityInsights i, Sport sport) {
  final pace = !showsSpeed(sport);
  final range = i.speedRange;
  if (range == null) return const [];
  String edge(double v) => pace ? formatPace(v) : formatDecimal(v);
  return [
    for (final b in speedBands(i, pace: pace))
      (
        switch ((b.from, b.to)) {
          (null, final to?) => '< ${edge(to)}',
          (final from?, null) => '> ${edge(from)}',
          (final from, final to) => '${edge(from!)}–${edge(to!)}',
        },
        b.seconds,
        _bandColor(b, range, pace),
      ),
  ];
}

Color _bandColor(SpeedBand b, (double, double) range, bool pace) {
  final from = b.from ?? b.to!, to = b.to ?? b.from!;
  final middle = (from + to) / 2;
  final speed = pace ? (middle > 0 ? 1000 / middle : double.maxFinite) : middle / 3.6;
  return speedColorIn(range, speed);
}
