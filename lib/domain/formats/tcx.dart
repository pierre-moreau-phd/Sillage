/// Lecture TCX (Garmin Training Center).
library;

import '../models.dart';

/// Lit une activité TCX : les `Trackpoint` avec position de tous les `Lap`, dans l'ordre.
///
/// Rend une activité de source `tcx`, d'identifiant neuf (`newId`), aux points nettoyés
/// (`cleanTrack`) ; sport d'après l'attribut `Sport` (`Running` → run, `Biking` → ride,
/// `walk` sinon) ; nom = `Notes` ou vide ; fréquence cardiaque si présente.
/// Lève `FormatException` avec un message clair si le XML est invalide ou sans point GPS.
Activity parseTcx(String xml) {
  throw UnimplementedError();
}
