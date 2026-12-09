/// Lecture FIT (format binaire Garmin).
library;

import 'dart:typed_data';

import '../models.dart';

/// Lit une activité FIT : messages `record` (position en semicercles, altitude, fréquence
/// cardiaque, horodatage depuis le 31-12-1989 UTC), sport d'après le message `sport` ou
/// `session` (`walk` sinon), nom vide.
///
/// Rend une activité de source `fit`, d'identifiant neuf (`newId`), aux points nettoyés
/// (`cleanTrack`). Lève `FormatException` avec un message clair si l'en-tête ou un message est
/// invalide, ou s'il n'y a aucun point GPS.
Activity parseFit(Uint8List bytes) {
  throw UnimplementedError();
}
