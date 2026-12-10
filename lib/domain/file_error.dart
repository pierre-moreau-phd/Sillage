/// Refus de lecture d'un fichier d'activité ou de `activities.csv` : un code, traduit par
/// l'écran (ARB), et un détail technique facultatif, jamais montré tel quel (relecture S4 6.1).
library;

/// Raison d'un refus de lecture.
enum FileError {
  /// Extension ni GPX, ni TCX, ni FIT (`.gz` compris), ou téléchargement sans un tel fichier.
  unsupported,

  /// Contenu illisible ou abîmé : XML ou FIT invalide, `.gz` ou zip abîmé, CSV tronqué.
  corrupt,

  /// XML lisible, mais d'un autre format que celui de l'extension (racine inattendue).
  wrongFormat,

  /// Aucun point dans le fichier (ni point horodaté, ni message `record`, ni activité TCX).
  noPoints,

  /// Des points, mais aucun de valide après le nettoyage.
  noValidPoint,

  /// Un seul point valide après le nettoyage : pas de tracé.
  singlePoint,

  /// Des points d'activité sans aucune position GPS (tapis, salle) : [NoTrackException].
  noPosition,

  /// Fichier trop gros pour être lu (téléchargement Garmin de plus de 64 Mo).
  tooLarge,

  /// `activities.csv` vide.
  csvEmpty,

  /// `activities.csv` sans une colonne nécessaire ; détail : le nom de la colonne.
  csvColumn,

  /// `activities.csv` : date illisible ; détail : le numéro de l'activité (ligne).
  csvDate,
}

/// Fichier refusé par un lecteur. Sous-classe de `FormatException` : les appelants qui ne
/// distinguent pas les causes l'attrapent comme avant ; [message] porte le détail technique.
class FileFormatException extends FormatException {
  /// Crée le refus [error], avec un détail technique facultatif.
  const FileFormatException(this.error, [super.message = '']);

  /// Raison, traduite par l'écran.
  final FileError error;

  @override
  String toString() => 'FileFormatException(${error.name}${message.isEmpty ? '' : ': $message'})';
}

/// Fichier d'activité lisible mais sans aucune position GPS (tapis, salle, musculation) :
/// Sillage ne garde que les sorties avec un tracé.
///
/// Précision (S3c) : la synchro Garmin compte ces séances à part, sans les traiter comme des
/// fichiers refusés.
class NoTrackException extends FileFormatException {
  /// Crée l'erreur.
  const NoTrackException([String detail = '']) : super(FileError.noPosition, detail);
}
