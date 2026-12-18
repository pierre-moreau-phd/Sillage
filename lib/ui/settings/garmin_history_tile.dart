import 'package:flutter/material.dart';

import '../../data/garmin/garmin_status.dart';
import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../tokens.dart';
import '../widgets/guarded.dart';
import 'garmin_text.dart';

/// Réglages > Garmin : import de tout l'historique (à lancer, en cours, interrompu, fait).
class GarminHistoryTile extends StatelessWidget {
  /// Crée la ligne pour l'état [status].
  const GarminHistoryTile({super.key, required this.status, required this.defaultName});

  /// État rangé de la synchro.
  final GarminStatus status;

  /// Nom proposé d'une sortie sans nom.
  final String Function(Activity a) defaultName;

  Future<void> _start(BuildContext context) async {
    final t = AppText.of(context);
    final result = await SillageScope.of(context).garmin.importHistory(defaultName: defaultName);
    if (!context.mounted) return;
    final text = garminResultText(t, result, asked: true);
    if (text != null) showGarminMessage(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final history = SillageScope.of(context).garmin.history;
    const padding = EdgeInsets.symmetric(horizontal: SillageSizes.page);
    final icon = Icon(Icons.history, color: colors.primary);
    if (history.running) {
      final progress = history.progress;
      return ListTile(
        contentPadding: padding,
        leading: icon,
        title: Text(
          progress == null
              ? t.garminHistoryListing
              : t.garminHistoryProgress(progress.$1, progress.$2),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: SillageSizes.gap / 2),
            LinearProgressIndicator(value: progress == null ? null : progress.$1 / progress.$2),
            const SizedBox(height: SillageSizes.gap / 2),
            Text(t.garminHistoryKeepOpen),
          ],
        ),
        trailing: IconButton(
          tooltip: t.garminHistoryStop,
          icon: const Icon(Icons.close),
          onPressed: history.stop,
        ),
      );
    }
    final at = status.historyAt;
    return ListTile(
      contentPadding: padding,
      leading: icon,
      title: Text(t.garminHistory),
      subtitle: Text(
        at == null
            ? t.garminHistoryBody
            : status.historyLeft > 0
            ? t.garminHistoryLeft(status.historyLeft)
            : t.garminHistoryDone(garminDay(at)),
      ),
      onTap: () => runGuarded(context, () => _start(context)),
    );
  }
}
