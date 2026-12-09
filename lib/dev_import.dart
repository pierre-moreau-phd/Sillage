/// Crochet de développement, **désactivé par défaut** : importe au lancement les fichiers d'un
/// dossier, par le code d'import de l'application, pour essayer les écrans sur l'émulateur avec
/// de vraies sorties (fichiers de `test/fixtures/`, sorties de `tool/parcours.dart`).
///
/// Activation à la construction seulement :
/// `flutter build apk --dart-define=SILLAGE_DEV_IMPORT=essai`, puis
/// un premier lancement (l'application crée le dossier : un dossier créé par `adb` ne lui est
/// pas lisible), puis
/// `adb -s emulator-5554 push <fichiers> /sdcard/Android/data/com.peetstudio.sillage/files/essai/`
/// et un second lancement (dossier externe propre à l'application : aucune autorisation
/// demandée). Les doublons (même sport, départ à 60 s près) sont ignorés : relancer
/// l'application ne réimporte rien.
/// Une version construite sans ce define n'a aucun effet.
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'ui/l10n/app_text.dart';
import 'ui/services.dart';
import 'ui/sport_text.dart';

/// Sous-dossier du dossier externe de l'application à importer ; vide = crochet inactif.
const devImportFolder = String.fromEnvironment('SILLAGE_DEV_IMPORT');

/// Importe les fichiers de [devImportFolder], s'il est défini et existe.
Future<void> runDevImport(AppServices services, AppText t) async {
  if (devImportFolder.isEmpty) return;
  final root = await getExternalStorageDirectory();
  if (root == null) return;
  try {
    // Dossier créé par l'application : un dossier créé par `adb` ne lui est pas lisible.
    final dir = Directory('${root.path}/$devImportFolder')..createSync(recursive: true);
    final files = dir.listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    await services.importer.importFiles(
      files,
      defaultName: (a) => proposedName(t, a.sport, a.start),
    );
  } on FileSystemException {
    // Crochet d'essai : un échec ne doit jamais empêcher l'application de démarrer.
  }
}
