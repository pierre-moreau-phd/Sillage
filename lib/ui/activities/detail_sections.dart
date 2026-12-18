/// Blocs du détail d'une activité : chiffres clés, records, segments, courbes, autres chiffres.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../record/figure.dart';
import '../tokens.dart';
import 'activity_detail_data.dart';
import 'activity_text.dart';

/// Distance, durée (déplacement), allure ou vitesse moyenne, D+ (du GPS ou de Garmin).
class KeyFigures extends StatelessWidget {
  /// Crée les chiffres clés.
  const KeyFigures({super.key, required this.stats, required this.sport, this.watch});

  /// Statistiques.
  final ActivityStats stats;

  /// Sport.
  final Sport sport;

  /// Chiffres de la montre : disent d'où vient le dénivelé.
  final WatchData? watch;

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
            label: watch?.ascent == null ? t.figureElevation : t.figureElevationGarmin,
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
