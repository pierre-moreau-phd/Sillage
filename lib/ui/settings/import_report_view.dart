import 'package:flutter/material.dart';

import '../../data/backup.dart' show backupExtension;
import '../../data/import_report.dart';
import '../error_text.dart';
import '../l10n/app_text.dart';
import '../tokens.dart';

/// Rapport d'un import : nombre de sorties importées, doublons ignorés, puis chaque fichier
/// en erreur avec sa raison (traduite d'après son type).
class ImportReportView extends StatelessWidget {
  /// Crée la vue.
  const ImportReportView({super.key, required this.report});

  /// Bilan à afficher.
  final ImportReport report;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final issues = report.issues;
    return Padding(
      padding: const EdgeInsets.all(SillageSizes.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.importImported(report.imported.length),
            style: text.titleMedium?.copyWith(color: colors.ink),
          ),
          if (report.skipped.isNotEmpty)
            Text(
              t.importSkipped(report.skipped.length),
              style: text.bodyMedium?.copyWith(color: colors.muted),
            ),
          if (issues.isNotEmpty) ...[
            const SizedBox(height: SillageSizes.gap),
            Text(
              t.importIssues(issues.length),
              style: text.bodyMedium?.copyWith(color: colors.alert),
            ),
            for (final issue in issues)
              Padding(
                padding: const EdgeInsets.only(top: SillageSizes.gap),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      importIssueLabel(t, issue),
                      style: text.bodyMedium?.copyWith(color: colors.ink),
                    ),
                    Text(
                      importIssueText(t, issue),
                      style: text.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Fichier en cause ; une sortie Garmin sans nom est nommée ici (relecture S4 6.1).
String importIssueLabel(AppText t, ImportIssue issue) =>
    issue.file.isEmpty ? t.garminUnnamed : issue.file;

/// Raison d'une erreur d'import, en français, d'après son type et le code du lecteur ; le
/// détail technique (message du système ou du lecteur) n'est jamais montré (relecture S4 6.1).
String importIssueText(AppText t, ImportIssue issue) => switch (issue.kind) {
  ImportIssueKind.missingFile => t.importIssueMissing,
  ImportIssueKind.unreadable => t.importIssueUnreadable,
  ImportIssueKind.invalid => t.importIssueInvalid(_reason(t, issue)),
  // Phrase propre plutôt que « Refusé : Ce FIT … : … » (essai S4, m12).
  ImportIssueKind.noTrack => t.importIssueNoTrack,
  ImportIssueKind.noFile => t.importIssueNoFile,
  ImportIssueKind.noCsv =>
    issue.error == null ? t.importIssueNoCsv : t.importIssueNoCsvReason(_reason(t, issue)),
  ImportIssueKind.failed => t.importIssueFailed,
  ImportIssueKind.unavailable => t.garminIssueUnavailable,
  ImportIssueKind.tooLarge => t.importIssueTooLarge,
  // Partagés vers Sillage : une sauvegarde ou une archive s'ouvrent ailleurs (essai S4, M4, m8).
  ImportIssueKind.unsupported => switch (issue.file.toLowerCase()) {
    final name when name.endsWith(backupExtension) => t.shareIssueBackup,
    final name when name.endsWith('.zip') => t.shareIssueZip,
    _ => t.shareIssueUnsupported,
  },
};

String _reason(AppText t, ImportIssue issue) {
  final error = issue.error;
  return error == null ? t.errorUnreadable : fileErrorText(t, error, issue.detail ?? '');
}
