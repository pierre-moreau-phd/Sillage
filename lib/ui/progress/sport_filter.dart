import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';

/// Filtre par sport : « Tous », puis chaque sport présent. Rien s'il y a moins de deux sports.
class SportFilter extends StatelessWidget {
  /// Crée le filtre ; [selected] null = tous les sports.
  const SportFilter({
    super.key,
    required this.sports,
    required this.selected,
    required this.onChanged,
    this.showAll = true,
  });

  /// Sports proposés (ceux qui ont au moins une activité), dans l'ordre de `Sport.values`.
  final List<Sport> sports;

  /// Sport choisi ; null = tous.
  final Sport? selected;

  /// Appelé avec le nouveau choix.
  final ValueChanged<Sport?> onChanged;

  /// Proposer « Tous » (faux : un sport est toujours choisi).
  final bool showAll;

  @override
  Widget build(BuildContext context) {
    if (sports.length < 2) return const SizedBox.shrink();
    final t = AppText.of(context);
    Widget chip(Sport? sport) => Padding(
      padding: const EdgeInsets.only(right: SillageSizes.gap),
      child: ChoiceChip(
        label: Text(sport == null ? t.progressAllSports : sportLabel(t, sport)),
        avatar: sport == null ? null : Icon(sportIcon(sport), size: SillageSizes.chipIcon),
        selected: selected == sport,
        showCheckmark: false,
        onSelected: (_) => onChanged(sport),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
      child: Row(children: [if (showAll) chip(null), for (final s in sports) chip(s)]),
    );
  }
}

/// Sports présents dans [all], dans l'ordre de `Sport.values`.
List<Sport> presentSports(Iterable<Sport> all) {
  final seen = all.toSet();
  return [
    for (final s in Sport.values)
      if (seen.contains(s)) s,
  ];
}
