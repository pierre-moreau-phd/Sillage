import 'package:flutter/material.dart';

import '../../data/effort_history.dart';
import '../../domain/domain.dart';
import '../activities/activity_text.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/empty_state.dart';
import '../widgets/reload_on_changes.dart';

/// Records personnels : pour chaque sport, le meilleur temps sur chaque distance (domaine
/// `personalRecords`, temps écoulé), avec la date et le nom de la sortie d'origine.
class RecordsScreen extends StatefulWidget {
  /// Crée l'écran.
  const RecordsScreen({super.key});

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> with ReloadOnChanges {
  List<PersonalRecord>? _records;
  Map<String, String> _names = const {};

  @override
  List<Stream<void>> changesOf(AppServices services) => [services.activities.changes];

  @override
  Future<void> reload() async {
    final services = SillageScope.of(context);
    final records = await services.activities.personalBests();
    final summaries = await services.activities.list();
    if (!mounted) return;
    setState(() {
      _records = records;
      _names = {for (final s in summaries) s.id: s.name};
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final records = _records;
    return Scaffold(
      appBar: AppBar(title: Text(t.recordsTitle)),
      body: switch (records) {
        null => const SizedBox.shrink(),
        [] => EmptyState(
          icon: Icons.emoji_events_outlined,
          title: t.recordsEmptyTitle,
          body: t.recordsEmptyBody,
        ),
        _ => ListView(
          padding: const EdgeInsets.only(bottom: SillageSizes.gapLarge),
          children: [
            // Les temps sont du temps écoulé, pas du temps en mouvement (essai S4, m1).
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SillageSizes.page,
                SillageSizes.gap,
                SillageSizes.page,
                0,
              ),
              child: Text(
                t.recordsElapsed,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: SillageColors.of(context).muted),
              ),
            ),
            for (final sport in Sport.values)
              if (records.any((r) => r.sport == sport)) ...[
                _SportHeader(sport: sport),
                for (final r in records.where((r) => r.sport == sport))
                  _RecordTile(record: r, activityName: _names[r.activityId]),
              ],
          ],
        ),
      },
    );
  }
}

class _SportHeader extends StatelessWidget {
  const _SportHeader({required this.sport});

  final Sport sport;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SillageSizes.page,
        SillageSizes.gapLarge,
        SillageSizes.page,
        SillageSizes.gap,
      ),
      child: Row(
        children: [
          Icon(sportIcon(sport), size: SillageSizes.chipIcon, color: colors.primary),
          const SizedBox(width: SillageSizes.gap),
          Text(
            sportLabel(AppText.of(context), sport),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: colors.ink),
          ),
        ],
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record, required this.activityName});

  final PersonalRecord record;

  /// Nom de la sortie d'origine ; null si elle n'est plus là (inattendu : ses records partent
  /// avec elle).
  final String? activityName;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
      title: Text(recordTargetLabel(t, record.target)),
      subtitle: Text(
        t.recordsOrigin(record.date.toLocal(), activityName ?? unknownValue),
        style: TextStyle(color: colors.muted),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        formatSeconds(record.seconds),
        style: figureStyle.copyWith(
          fontSize: Theme.of(context).textTheme.titleLarge?.fontSize,
          color: colors.ink,
        ),
      ),
    );
  }
}
