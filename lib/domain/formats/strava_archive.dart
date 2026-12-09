/// Archive de compte Strava (le dossier que Strava fournit sur demande).
///
/// Seule passerelle avec Strava : des fichiers ouverts, jamais l'API (décision 001).
library;

import '../sport.dart';
import '../src/csv.dart';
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
/// main) sont omises. Lève `FormatException` si une de ces colonnes manque.
///
/// Précisions (S1) : une colonne en double (l'export réel répète `Elapsed Time`, `Distance`…)
/// compte à sa première occurrence ; dates aussi au format `9 déc. 2026, 07:30:00` (archive
/// en français) ou ISO 8601, espaces insécables acceptés ; une date illisible lève
/// `FormatException` en citant l'activité ; nom et chemin sans espaces autour.
List<StravaArchiveEntry> parseStravaActivitiesCsv(String csv) {
  final rows = parseCsv(csv);
  if (rows.isEmpty) throw const FormatException('activities.csv est vide.');
  final header = [for (final h in rows.first) h.trim()];
  int column(String name) {
    final i = header.indexOf(name);
    if (i < 0) throw FormatException('activities.csv : colonne « $name » absente.');
    return i;
  }

  final name = column('Activity Name'), type = column('Activity Type');
  final date = column('Activity Date'), file = column('Filename');
  final out = <StravaArchiveEntry>[];
  for (var r = 1; r < rows.length; r++) {
    final row = rows[r];
    String cell(int i) => i < row.length ? row[i].trim() : '';
    final path = cell(file);
    if (path.isEmpty) continue;
    final when = parseStravaDate(cell(date));
    if (when == null) {
      throw FormatException('activities.csv, activité n° $r : date illisible « ${cell(date)} ».');
    }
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
/// Les libellés français d'une archive en français (`Course à pied`, `Vélo`, `Marche`,
/// `Randonnée`…) donnent le même résultat.
///
/// Précision (S1) : les autres libellés courants (`Trail`, `VTT`, `Gravel`, `Velomobile`…)
/// sont reconnus par mots-clés.
Sport sportFromStravaType(String type) => sportFromLabel(type) ?? Sport.other;
