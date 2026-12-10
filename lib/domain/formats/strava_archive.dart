/// Archive de compte Strava (le dossier que Strava fournit sur demande).
///
/// Seule passerelle avec Strava : des fichiers ouverts, jamais l'API (décision 001).
library;

import '../file_error.dart';
import '../sport.dart';
import '../src/csv.dart';
import '../src/import_guard.dart';
import '../src/text_values.dart';

/// Une ligne utile de `activities.csv`.
class StravaArchiveEntry {
  /// Crée une entrée.
  const StravaArchiveEntry({
    required this.name,
    required this.sport,
    required this.path,
    required this.date,
  });

  /// Nom de l'activité (colonne `Activity Name`).
  final String name;

  /// Sport, d'après la colonne `Activity Type` ([sportFromStravaType]).
  final Sport sport;

  /// Chemin du fichier relatif à la racine de l'archive (colonne `Filename`), par exemple
  /// `activities/123456.fit.gz`.
  final String path;

  /// Départ (colonne `Activity Date`, écrite en UTC par Strava, au format anglais
  /// `Mar 15, 2024, 7:12:33 AM` — à confirmer sur une vraie archive), en UTC.
  final DateTime date;

  @override
  bool operator ==(Object other) =>
      other is StravaArchiveEntry &&
      other.name == name &&
      other.sport == sport &&
      other.path == path &&
      other.date == date;

  @override
  int get hashCode => Object.hash(name, sport, path, date);
}

/// Lit `activities.csv` : une entrée par activité qui a un fichier, dans l'ordre du fichier.
///
/// CSV standard (guillemets, virgules et retours à la ligne dans les champs) ; colonnes repérées
/// par leur nom dans la ligne d'en-tête (`Activity Name`, `Activity Type`, `Activity Date`,
/// `Filename`), quelle que soit leur position. Les lignes sans fichier (activités saisies à la
/// main) sont omises. Lève `FileFormatException` : `csvColumn` si une de ces colonnes manque,
/// `csvEmpty`, `corrupt` (guillemet non fermé).
///
/// Les en-têtes français (`Nom de l'activité`, `Type d'activité`, `Date de l'activité`,
/// `Nom du fichier`) sont acceptés aussi.
///
/// Précisions (S1) : une colonne en double (l'export réel répète `Elapsed Time`, `Distance`…)
/// compte à sa première occurrence ; dates aussi au format `9 déc. 2026, 07:30:00` (archive
/// en français) ou ISO 8601, espaces insécables acceptés ; une date illisible lève `csvDate`
/// (détail : le numéro de l'activité) ; nom et chemin sans espaces autour.
List<StravaArchiveEntry> parseStravaActivitiesCsv(String csv) {
  final rows = guardImport(() => parseCsv(csv));
  final (:name, :type, :date, :file) = _columns(rows);
  final out = <StravaArchiveEntry>[];
  for (var r = 1; r < rows.length; r++) {
    final row = rows[r];
    String cell(int i) => i < row.length ? row[i].trim() : '';
    final path = cell(file);
    if (path.isEmpty) continue;
    final when = parseStravaDate(cell(date));
    if (when == null) throw FileFormatException(FileError.csvDate, '$r');
    out.add(
      StravaArchiveEntry(
        name: cell(name),
        sport: sportFromStravaType(cell(type)),
        path: path,
        date: when,
      ),
    );
  }
  return out;
}

/// Sport Sillage d'un type d'activité Strava, sans tenir compte de la casse ni des espaces.
///
/// `Run`, `Trail Run`, `Virtual Run` → run ; `Ride`, `Virtual Ride`, `E-Bike Ride`,
/// `Mountain Bike Ride`, `Gravel Ride` → ride ; `Walk` → walk ; `Hike` → hike ; inconnu (ski,
/// natation, kayak, type vide…) → other, jamais la marche par défaut.
/// Noms des activités de `activities.csv` sans fichier (saisies à la main) : elles ne sont pas
/// importées, mais le rapport les cite (essai S4, m7). Mêmes erreurs que
/// [parseStravaActivitiesCsv].
List<String> stravaRowsWithoutFile(String csv) {
  final rows = guardImport(() => parseCsv(csv));
  final (:name, type: _, date: _, :file) = _columns(rows);
  String cell(List<String> row, int i) => i < row.length ? row[i].trim() : '';
  return [
    for (final row in rows.skip(1))
      if (cell(row, file).isEmpty && row.any((c) => c.trim().isNotEmpty)) cell(row, name),
  ];
}

/// Colonnes utiles de l'en-tête : anglais, ou français d'une archive en français (relecture S4
/// 3.5, à confirmer sur une vraie archive) ; la première variante trouvée compte.
({int name, int type, int date, int file}) _columns(List<List<String>> rows) {
  if (rows.isEmpty) throw const FileFormatException(FileError.csvEmpty);
  final header = [for (final h in rows.first) h.trim().replaceAll('’', "'")];
  int column(List<String> names) {
    for (final name in names) {
      final i = header.indexOf(name);
      if (i >= 0) return i;
    }
    throw FileFormatException(FileError.csvColumn, names.first);
  }

  return (
    name: column(['Activity Name', "Nom de l'activité"]),
    type: column(['Activity Type', "Type d'activité"]),
    date: column(['Activity Date', "Date de l'activité"]),
    file: column(['Filename', 'Nom du fichier', 'Nom de fichier']),
  );
}

/// Les libellés français d'une archive en français (`Course à pied`, `Vélo`, `Marche`,
/// `Randonnée`…) donnent le même résultat.
///
/// Précision (S1) : les autres libellés courants (`Trail`, `VTT`, `Gravel`, `Velomobile`…)
/// sont reconnus par mots-clés.
Sport sportFromStravaType(String type) => sportFromLabel(type) ?? Sport.other;
