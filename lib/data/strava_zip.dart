/// Extraction de l'archive de compte Strava (`.zip`) avant son import.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import 'importer.dart' show maxImportBytes;
import 'zip_entry.dart';

/// Pourquoi une archive est refusée (le texte affiché vient des ARB).
enum StravaZipError {
  /// Le fichier n'est pas un zip lisible (ou c'est un zip vide).
  notZip,

  /// Le zip ne contient pas de `activities.csv`.
  noCsv,
}

/// Archive refusée.
class StravaZipException implements Exception {
  /// Crée l'erreur.
  const StravaZipException(this.error);

  /// Raison.
  final StravaZipError error;

  @override
  String toString() => 'StravaZipException(${error.name})';
}

/// Extrait de [zip] ce que l'import lit — `activities.csv` et les fichiers du dossier
/// `activities/` — dans [into] (créé au besoin), et rend le dossier qui contient
/// `activities.csv`, à passer à `ActivityImporter.importStravaArchive`.
///
/// Le reste de l'archive (photos, profil…) n'est pas extrait. L'archive peut être rangée dans un
/// dossier : le `activities.csv` le moins profond sert de racine. Les noms suspects (`..`,
/// sous-dossiers, fichiers cachés) sont ignorés. Le travail se fait dans un autre isolat ; le zip
/// est lu en flux depuis le disque. Lève [StravaZipException].
Future<Directory> extractStravaZip(File zip, Directory into) async {
  final error = await _extractTask(zip.path, into.path);
  if (error != null) throw StravaZipException(error);
  return into;
}

const _csvName = 'activities.csv';
final _activityFile = RegExp(r'^activities/[^/\\.][^/\\]*$');

Future<StravaZipError?> _extractTask(String zipPath, String dir) => Isolate.run(() {
  final InputFileStream input;
  try {
    input = InputFileStream(zipPath);
  } on Object {
    return StravaZipError.notZip;
  }
  try {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeStream(input);
    } on Object {
      return StravaZipError.notZip;
    }
    // Un fichier qui n'est pas un zip est lu comme une archive vide.
    if (archive.isEmpty) return StravaZipError.notZip;
    String? csv;
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll(r'\', '/');
      if (name != _csvName && !name.endsWith('/$_csvName')) continue;
      if (csv == null || name.length < csv.length) csv = name;
    }
    if (csv == null) return StravaZipError.noCsv;
    final prefix = csv.substring(0, csv.length - _csvName.length);
    Directory('$dir/activities').createSync(recursive: true);
    for (final entry in archive) {
      final name = entry.name.replaceAll(r'\', '/');
      if (!entry.isFile || !name.startsWith(prefix)) continue;
      final relative = name.substring(prefix.length);
      if (relative != _csvName && !_activityFile.hasMatch(relative)) continue;
      final target = '$dir/$relative';
      if (!writeZipEntry(entry, target, maxImportBytes)) {
        // Trop gros : fichier creux de la taille annoncée, que l'import refuse comme « plus de
        // 64 Mo » au lieu de le dire absent (relecture S4 2.3).
        final raf = File(target).openSync(mode: FileMode.write);
        try {
          raf.truncateSync(entry.size);
        } finally {
          raf.closeSync();
        }
      }
    }
    return null;
  } finally {
    input.closeSync();
  }
});
