/// Lecture et écriture GPX 1.1.
library;

import '../models.dart';

/// Lit une activité GPX (1.0 ou 1.1) : tous les `trkpt` de toutes les traces, dans l'ordre.
///
/// Rend une activité de source `gpx`, d'identifiant neuf (`newId`), aux points nettoyés
/// (`cleanTrack`) ; nom = `trk/name` (vide sinon) ; sport d'après `trk/type` (`walk` sinon).
/// Lève `FormatException` avec un message clair si le XML est invalide ou s'il n'y a aucun point
/// horodaté.
Activity parseGpx(String xml) {
  throw UnimplementedError();
}

/// Écrit [a] en GPX 1.1 : nom, type (sport), points avec altitude et horodatage UTC, fréquence
/// cardiaque en extension `gpxtpx:hr` si présente. Relire le résultat avec [parseGpx] redonne
/// les mêmes points, le même nom et le même sport.
String toGpx(Activity a) {
  throw UnimplementedError();
}
