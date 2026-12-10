/// Garde-fous communs aux lecteurs de fichiers.
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import '../models.dart';
import '../sport.dart';
import 'track_filter.dart';

/// Exécute la lecture [read] d'un fichier [format] : toute erreur autre qu'une
/// `FormatException` (index hors limites d'un fichier corrompu, par exemple) devient une
/// `FormatException` au message clair. Aucune autre exception ne sort d'un lecteur.
T guardImport<T>(String format, T Function() read) {
  try {
    return read();
  } on FormatException {
    rethrow;
  } catch (e) {
    throw FormatException('Fichier $format illisible ou corrompu ($e).');
  }
}

/// Activité importée : identifiant neuf, départ = premier point. [raw] est nettoyé par
/// `cleanWithGaps` (les trous du filtre s'ajoutent à [pauses]). Lève `FormatException` si le
/// nettoyage laisse moins de 2 points : pas de tracé.
Activity importedActivity({
  required String format,
  required String source,
  required Sport sport,
  required String name,
  required List<TrackPoint> raw,
  List<TimeRange> pauses = const [],
}) {
  final cleaned = cleanWithGaps(raw, sport, pauses: pauses);
  final points = cleaned.points;
  if (points.isEmpty) {
    throw FormatException('Ce $format ne contient aucun point GPS valide.');
  }
  if (points.length < 2) {
    throw FormatException('Ce $format n\'a qu\'un seul point GPS valide : pas de tracé.');
  }
  return Activity(
    id: newId(),
    sport: sport,
    name: name,
    start: points.first.time,
    points: List.unmodifiable(points),
    pauses: List.unmodifiable(cleaned.pauses),
    source: source,
  );
}
