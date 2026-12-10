/// Lecture d'un fichier d'activité quel que soit son format.
library;

import 'dart:convert';
import 'dart:io' show GZipCodec;
import 'dart:typed_data';

import '../file_error.dart';
import '../models.dart';
import '../sport.dart';
import '../src/import_guard.dart';
import 'fit.dart';
import 'gpx.dart';
import 'tcx.dart';

/// Lit le fichier [fileName] de contenu [bytes] selon son extension, sans tenir compte de la
/// casse : `.gpx`, `.tcx`, `.fit`, chacune éventuellement suivie de `.gz` (décompressé avec
/// `GZipCodec` de `dart:io`). Texte GPX et TCX en UTF-8 ; espaces et BOM en tête ignorés.
///
/// Lève `FileFormatException` pour une extension inconnue (`unsupported`) ou un contenu invalide
/// (voir `parseGpx`, `parseTcx`, `parseFit`).
///
/// Précision (S1) : [fileName] peut être un chemin (`activities/123.fit.gz`) ; un octet UTF-8
/// invalide devient le caractère de remplacement (fichiers d'origine inconnue).
///
/// [sport], s'il est fourni, prime sur le sport du fichier, pour le nettoyage (plafond de
/// vitesse) comme pour `Activity.sport` : un fichier de l'archive Strava sans type de sport
/// est lu avec le sport de `activities.csv`, pas avec le plafond de la marche.
Activity parseActivityFile(String fileName, Uint8List bytes, {Sport? sport}) {
  var name = fileName.trim().toLowerCase();
  var data = bytes;
  if (name.endsWith('.gz')) {
    name = name.substring(0, name.length - 3);
    // `.gz` abîmé ou tronqué : `FileError.corrupt` (par `guardImport`).
    data = guardImport(() => Uint8List.fromList(GZipCodec().decode(bytes)));
  }
  if (name.endsWith('.fit')) return parseFit(data, sport: sport);
  if (name.endsWith('.gpx')) return parseGpx(_text(data), sport: sport);
  if (name.endsWith('.tcx')) return parseTcx(_text(data), sport: sport);
  throw FileFormatException(FileError.unsupported, fileName);
}

String _text(Uint8List data) {
  final text = utf8.decode(data, allowMalformed: true);
  final start = text.startsWith('﻿') ? 1 : 0;
  return text.substring(start).trimLeft();
}
