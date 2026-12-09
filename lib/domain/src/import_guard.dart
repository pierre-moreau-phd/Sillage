/// Garde-fous communs aux lecteurs de fichiers.
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import '../models.dart';
import '../sport.dart';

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

/// Activité importée : identifiant neuf, départ = premier point. Lève `FormatException` si le
/// nettoyage n'a laissé aucun point.
Activity importedActivity({
  required String format,
  required String source,
  required Sport sport,
  required String name,
  required List<TrackPoint> points,
  List<TimeRange> pauses = const [],
}) {
  if (points.isEmpty) {
    throw FormatException('Ce $format ne contient aucun point GPS valide.');
  }
  return Activity(
    id: newId(),
    sport: sport,
    name: name,
    start: points.first.time,
    points: List.unmodifiable(points),
    pauses: List.unmodifiable(pauses),
    source: source,
  );
}
