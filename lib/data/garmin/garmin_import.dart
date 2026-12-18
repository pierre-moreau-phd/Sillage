/// Import d'une nouvelle sortie Garmin : téléchargement, puis `ActivityImporter`.
library;

import '../../domain/domain.dart' show ActivitySource, FileFormatException;
import '../import_report.dart';
import '../importer.dart';
import 'garmin_activity.dart';
import 'garmin_api.dart';
import 'garmin_session.dart';

/// Télécharge et importe une activité ; un fichier absent ou illisible devient une erreur du
/// rapport (le curseur avance quand même : on ne bute pas sur elle à chaque synchro).
Future<ImportReport> importGarminOuting(
  GarminSession session,
  ActivityImporter importer,
  String key,
  GarminActivity a,
  DefaultName defaultName,
) async {
  final label = a.name ?? ''; // sans nom : l'écran la nomme (relecture S4 6.1)
  ImportReport refused(ImportIssue issue) =>
      ImportReport(imported: const [], skipped: const [], issues: [issue]);
  try {
    final download = await session.call(key, (t) => session.api.download(t, a.id));
    final file = garminActivityFile(a.id, download);
    return await importer.importBytes(
      file.name,
      file.bytes,
      label: label,
      name: a.name,
      sport: a.sport,
      source: ActivitySource.garmin,
      summary: a.figures,
      defaultName: defaultName,
    );
  } on FileFormatException catch (e) {
    return refused(ImportIssue(label, ImportIssueKind.invalid, e.message, e.error));
  } on GarminException catch (e) {
    if (e.error != GarminError.notFound) rethrow;
    return refused(ImportIssue(label, ImportIssueKind.unavailable));
  }
}
