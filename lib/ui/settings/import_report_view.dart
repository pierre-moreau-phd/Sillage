import 'package:flutter/material.dart';

import '../../data/backup.dart' show backupExtension;
import '../../data/import_report.dart';
import '../format.dart';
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
                    Text(issue.file, style: text.bodyMedium?.copyWith(color: colors.ink)),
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

/// Raison d'une erreur d'import, en français. Le détail du lecteur (déjà en français) est
/// repris pour un fichier refusé ; celui du système, souvent en anglais, n'est montré que pour
/// une erreur inattendue.
String importIssueText(AppText t, ImportIssue issue) => switch (issue.kind) {
  ImportIssueKind.missingFile => t.importIssueMissing,
  ImportIssueKind.unreadable => t.importIssueUnreadable,
  ImportIssueKind.invalid => t.importIssueInvalid(issue.detail ?? unknownValue),
  // Phrase propre plutôt que « Refusé : Ce FIT … : … » (essai S4, m12).
  ImportIssueKind.noTrack => t.importIssueNoTrack,
  ImportIssueKind.noFile => t.importIssueNoFile,
  ImportIssueKind.noCsv => t.importIssueNoCsv,
  ImportIssueKind.failed => t.importIssueFailed(issue.detail ?? unknownValue),
  ImportIssueKind.unavailable => t.garminIssueUnavailable,
  ImportIssueKind.tooLarge => t.importIssueTooLarge,
  // Partagés vers Sillage : une sauvegarde ou une archive s'ouvrent ailleurs (essai S4, M4, m8).
  ImportIssueKind.unsupported => switch (issue.file.toLowerCase()) {
    final name when name.endsWith(backupExtension) => t.shareIssueBackup,
    final name when name.endsWith('.zip') => t.shareIssueZip,
    _ => t.shareIssueUnsupported,
  },
};
