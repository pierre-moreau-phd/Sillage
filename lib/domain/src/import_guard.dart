/// Garde-fous communs aux lecteurs de fichiers.
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import '../file_error.dart';
import '../models.dart';
import '../sport.dart';
import '../watch.dart';
import 'track_filter.dart';

/// Exécute une lecture [read] : toute erreur autre qu'une `FileFormatException` (XML ou FIT
/// invalide, index hors limites d'un fichier corrompu…) devient une `FileFormatException`
/// `FileError.corrupt`, son message en détail technique. Aucune autre exception ne sort d'un
/// lecteur.
T guardImport<T>(T Function() read) {
  try {
    return read();
  } on FileFormatException {
    rethrow;
  } on FormatException catch (e) {
    throw FileFormatException(FileError.corrupt, e.message);
  } catch (e) {
    throw FileFormatException(FileError.corrupt, '$e');
  }
}

/// Activité importée : identifiant neuf, départ = premier point. [raw] est nettoyé par
/// `cleanWithGaps` (les trous du filtre s'ajoutent à [pauses]). Lève `FileFormatException`
/// (`noValidPoint`, `singlePoint`) si le nettoyage laisse moins de 2 points : pas de tracé.
Activity importedActivity({
  required String source,
  required Sport sport,
  required String name,
  required List<TrackPoint> raw,
  List<TimeRange> pauses = const [],
  WatchData? watch,
}) {
  final cleaned = cleanWithGaps(raw, sport, pauses: pauses);
  final points = cleaned.points;
  if (points.isEmpty) throw const FileFormatException(FileError.noValidPoint);
  if (points.length < 2) throw const FileFormatException(FileError.singlePoint);
  return Activity(
    id: newId(),
    sport: sport,
    name: name,
    start: points.first.time,
    points: List.unmodifiable(points),
    pauses: List.unmodifiable(cleaned.pauses),
    source: source,
    watch: watch,
  );
}
