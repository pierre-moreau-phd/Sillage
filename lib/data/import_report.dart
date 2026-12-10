/// Rapport d'un import : importées, ignorées (doublons), en erreur avec leur raison.
library;

import '../domain/domain.dart' show FileError;

/// Raison d'une erreur d'import (le texte affiché vient des ARB, selon le type).
enum ImportIssueKind {
  /// Fichier cité par `activities.csv` mais absent du dossier.
  missingFile,

  /// Fichier illisible (droits, disque) ; [ImportIssue.detail] : message du système.
  unreadable,

  /// Contenu refusé par le lecteur (format inconnu, XML ou FIT invalide, aucun point GPS) ;
  /// [ImportIssue.error] : la raison du lecteur.
  invalid,

  /// `activities.csv` absent ou illisible ; [ImportIssue.error] : la raison du lecteur s'il a
  /// été lu.
  noCsv,

  /// Autre erreur ; [ImportIssue.detail] : message de l'erreur (technique, pas affiché).
  failed,

  /// Fichier d'une sortie Garmin introuvable ou interdit au téléchargement (403, 404, 410).
  unavailable,

  /// Fichier partagé qui n'est ni un GPX, ni un TCX, ni un FIT (d'après son nom) : pas lu.
  unsupported,

  /// Fichier lisible sans aucune position GPS (tapis, salle). La synchro Garmin compte ces
  /// séances à part.
  noTrack,

  /// Fichier plus gros que `maxImportBytes` : pas lu (relecture S4 2.1).
  tooLarge,

  /// Ligne de `activities.csv` sans fichier (activité saisie à la main) : rien à importer,
  /// [ImportIssue.file] = nom de l'activité (essai S4, m7).
  noFile,
}

/// Une erreur d'import.
class ImportIssue {
  /// Crée une erreur.
  const ImportIssue(this.file, this.kind, [this.detail, this.error]);

  /// Nom du fichier en cause (chemin relatif dans une archive) ; vide pour une sortie Garmin
  /// sans nom (l'écran la nomme).
  final String file;

  /// Type d'erreur.
  final ImportIssueKind kind;

  /// Détail technique (message du lecteur ou du système) : pour le journal, jamais affiché.
  final String? detail;

  /// Raison donnée par le lecteur (`FileFormatException`), traduite par l'écran.
  final FileError? error;

  @override
  String toString() =>
      '$file : ${kind.name}${error == null ? '' : ' ${error!.name}'}'
      '${detail == null ? '' : ' ($detail)'}';
}

/// Bilan d'un import.
class ImportReport {
  /// Crée un bilan.
  const ImportReport({required this.imported, required this.skipped, required this.issues});

  /// Bilan vide.
  static const empty = ImportReport(imported: [], skipped: [], issues: []);

  /// Noms des fichiers importés.
  final List<String> imported;

  /// Noms des fichiers ignorés : doublons (même sport, départ à 60 s près d'une activité déjà
  /// présente ou importée plus tôt dans le même lot).
  final List<String> skipped;

  /// Fichiers en erreur, avec leur raison.
  final List<ImportIssue> issues;

  /// Nombre total de fichiers traités.
  int get total => imported.length + skipped.length + issues.length;
}

/// Avancement d'un import : [done] fichiers traités sur [total].
typedef ImportProgress = void Function(int done, int total);
