/// Écran Enregistrer au lancement, si une sortie a été interrompue par un arrêt brutal.
library;

import 'package:flutter/material.dart';

import '../../record/recorder_service.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/settings_button.dart';

/// Propose de reprendre la sortie interrompue ou de l'enregistrer telle quelle.
class RecoveryView extends StatelessWidget {
  /// Crée la vue.
  const RecoveryView({
    super.key,
    required this.pending,
    required this.busy,
    required this.onResume,
    required this.onSaveAsIs,
  });

  /// Sortie trouvée dans le journal.
  final PendingRecording pending;

  /// Vrai pendant une action (boutons inactifs).
  final bool busy;

  /// « Reprendre la sortie interrompue ».
  final VoidCallback onResume;

  /// « L'enregistrer telle quelle ».
  final VoidCallback onSaveAsIs;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final material = MaterialLocalizations.of(context);
    final started = pending.startedAt.toLocal();
    return Scaffold(
      appBar: AppBar(title: Text(t.tabRecord), actions: const [SettingsButton()]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(SillageSizes.page),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(sportIcon(pending.sport), size: SillageSizes.emptyIcon, color: colors.primary),
              const SizedBox(height: SillageSizes.gapLarge),
              Text(
                t.recoveryTitle,
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: SillageSizes.gap),
              Text(
                t.recoveryBody(
                  sportLabel(t, pending.sport),
                  material.formatMediumDate(started),
                  material.formatTimeOfDay(
                    TimeOfDay.fromDateTime(started),
                    alwaysUse24HourFormat: true,
                  ),
                  formatKm(pending.snapshot.distance),
                ),
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: SillageSizes.gapLarge),
              FilledButton(onPressed: busy ? null : onResume, child: Text(t.recoveryResume)),
              const SizedBox(height: SillageSizes.gap),
              OutlinedButton(onPressed: busy ? null : onSaveAsIs, child: Text(t.recoverySave)),
            ],
          ),
        ),
      ),
    );
  }
}
