/// Relecture des sorties Garmin rangées par une version plus ancienne (`watchReaderVersion`) :
/// leur fichier est téléchargé une fois de plus pour y prendre cadence, puissance, chiffres et
/// distance de la montre.
library;

import '../../domain/domain.dart' show FileFormatException;
import '../activity_repository.dart' show duplicateTolerance;
import '../garmin_outings.dart';
import '../importer.dart';
import 'garmin_activity.dart';
import 'garmin_api.dart';
import 'garmin_session.dart';

/// Version de lecture à partir de laquelle le fichier a tout donné : seul le résumé manque.
const _fileComplete = 2;

/// Complète les sorties, avec [limit] téléchargements au plus ; rend leur nombre. [keepGoing] faux : arrêt avant la
/// suivante (clé retirée).
///
/// Une sortie absente de la liste Garmin, ou au fichier illisible, n'est plus redemandée. Une
/// coupure réseau laisse le reste pour la synchro suivante ; seul un 429 remonte
/// (`GarminException`), pour que la synchro attende.
Future<int> completeGarminOutings(
  GarminSession session,
  ActivityImporter importer,
  String key, {
  required int pageSize,
  required int maxPages,
  required int limit,
  required bool Function() keepGoing,
}) async {
  final activities = importer.activities;
  final old = await activities.toReread();
  if (old.isEmpty) return 0;
  var completed = 0, downloads = 0;
  try {
    final listed = await session.listSince(
      key,
      old.first.start.subtract(const Duration(days: 1)).toLocal(),
      pageSize: pageSize,
      maxPages: maxPages,
    );
    final whole = listed.length < pageSize * maxPages;
    for (final outing in old) {
      if (!keepGoing()) break;
      final match = matchingActivity(outing.start, listed);
      if (match == null) {
        if (whole) await activities.markRead(outing.id);
        continue;
      }
      if (outing.reader >= _fileComplete) {
        await activities.addSummary(outing.id, match.figures);
        completed++;
        continue;
      }
      if (downloads++ >= limit) continue;
      if (await _complete(session, importer, key, outing, match)) {
        completed++;
      } else {
        await activities.markRead(outing.id);
      }
    }
  } on GarminException catch (e) {
    if (e.error == GarminError.rateLimited) rethrow;
  } finally {
    if (completed > 0) activities.notifyChanged();
  }
  return completed;
}

/// Activité Garmin de [listed] dont la sortie rangée partie à [start] est tirée : celle qui se
/// déroulait à cet instant, à 60 s près ; la dernière partie s'il y en a plusieurs.
///
/// Les deux départs diffèrent : Sillage part du premier point GPS, la montre du chrono, parfois
/// lancé bien avant le signal (83 s sur la sortie du 16-12-2026).
GarminActivity? matchingActivity(DateTime start, List<GarminActivity> listed) {
  GarminActivity? best;
  for (final a in listed) {
    final end = a.start.add(a.elapsed ?? Duration.zero).add(duplicateTolerance);
    final during = !start.isBefore(a.start.subtract(duplicateTolerance)) && !start.isAfter(end);
    if (during && (best == null || a.start.isAfter(best.start))) best = a;
  }
  return best;
}

Future<bool> _complete(
  GarminSession session,
  ActivityImporter importer,
  String key,
  StoredOuting outing,
  GarminActivity a,
) async {
  try {
    final file = garminActivityFile(
      a.id,
      await session.call(key, (t) => session.api.download(t, a.id)),
    );
    return await importer.reimport(outing, file.name, file.bytes, summary: a.figures);
  } on FileFormatException {
    return false;
  } on GarminException catch (e) {
    if (e.error != GarminError.notFound) rethrow;
    return false;
  }
}
