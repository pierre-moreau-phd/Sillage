/// Choix de fichiers, partage et dossier temporaire (remplaçables dans les tests).
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../share/share_inbox.dart';

/// Ce que les écrans Import et Sauvegarde demandent au système.
abstract interface class FileActions {
  /// Fichiers choisis par l'utilisateur (plusieurs permis) ; vide s'il annule.
  Future<List<File>> pickFiles();

  /// Un fichier choisi ; null s'il annule.
  Future<File?> pickFile();

  /// Propose [file] aux autres applications (Drive, courriel, Fichiers…). Le futur peut ne
  /// jamais finir (partage vers Sillage lui-même) : ne pas l'attendre pour rendre la main.
  Future<void> share(File file);

  /// Ouvre le GPX [file] dans Garmin Connect, qui l'envoie à la montre ; faux si l'application
  /// n'est pas là. Le partage ordinaire n'y mène pas (décision 009).
  Future<bool> openInGarminConnect(File file);

  /// Enregistre une copie de [file] là où l'utilisateur choisit (document créé par Android) ;
  /// faux s'il annule.
  Future<bool> saveAs(File file, {required String mimeType});

  /// Dossier temporaire de l'application.
  Future<Directory> tempDir();

  /// Supprime les copies des fichiers choisis.
  Future<void> cleanUp();
}

/// [FileActions] du téléphone : `file_picker`, `share_plus`, `path_provider`.
///
/// Sur Android, le sélecteur copie chaque fichier choisi dans le cache de l'application : on lit
/// donc un vrai chemin. Pas de filtre d'extension : Android ne connaît pas le type MIME des
/// `.gpx`, `.tcx` ou `.fit` et les griserait ; le lecteur refuse ce qu'il ne sait pas lire.
class DeviceFileActions implements FileActions {
  /// Crée l'accès au système.
  const DeviceFileActions();

  @override
  Future<List<File>> pickFiles() async {
    final picked = await FilePicker.pickFiles();
    return [
      for (final f in picked)
        if (f.path case final path?) File(path),
    ];
  }

  @override
  Future<File?> pickFile() async {
    final path = (await FilePicker.pickFile())?.path;
    return path == null ? null : File(path);
  }

  @override
  Future<void> share(File file) => SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));

  @override
  Future<bool> openInGarminConnect(File file) async =>
      await const MethodChannel(
        DeviceShareInbox.name,
      ).invokeMethod<bool>('openInGarminConnect', file.path) ??
      false;

  @override
  Future<bool> saveAs(File file, {required String mimeType}) async {
    final name = file.uri.pathSegments.last;
    // Par morceaux quand le système le permet : une sauvegarde peut peser des dizaines de Mo.
    final uri = FilePicker.supportsSaveFileFromStream
        ? await FilePicker.saveFileFromStream(
            fileName: name,
            mimeType: mimeType,
            data: file.openRead().map((c) => c is Uint8List ? c : Uint8List.fromList(c)),
          )
        : await FilePicker.saveFile(
            fileName: name,
            mimeType: mimeType,
            bytes: await file.readAsBytes(),
          );
    return uri != null;
  }

  @override
  Future<Directory> tempDir() => getTemporaryDirectory();

  @override
  Future<void> cleanUp() => FilePicker.clearTemporaryFiles();
}
