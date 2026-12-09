/// Lecture d'un fichier d'activité quel que soit son format.
library;

import 'dart:typed_data';

import '../models.dart';

/// Lit le fichier [fileName] de contenu [bytes] selon son extension, sans tenir compte de la
/// casse : `.gpx`, `.tcx`, `.fit`, chacune éventuellement suivie de `.gz` (décompressé avec
/// `GZipCodec` de `dart:io`). Texte GPX et TCX en UTF-8 ; espaces et BOM en tête ignorés.
///
/// Lève `FormatException` pour une extension inconnue ou un contenu invalide (voir `parseGpx`,
/// `parseTcx`, `parseFit`).
Activity parseActivityFile(String fileName, Uint8List bytes) {
  throw UnimplementedError();
}
