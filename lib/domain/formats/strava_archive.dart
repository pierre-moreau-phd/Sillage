/// Archive de compte Strava (le dossier que Strava fournit sur demande).
///
/// Seule passerelle avec Strava : des fichiers ouverts, jamais l'API (décision 001).
library;

import '../sport.dart';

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
List<StravaArchiveEntry> parseStravaActivitiesCsv(String csv) {
  throw UnimplementedError();
}

/// Sport Sillage d'un type d'activité Strava, sans tenir compte de la casse ni des espaces.
///
/// `Run`, `Trail Run`, `Virtual Run` → run ; `Ride`, `Virtual Ride`, `E-Bike Ride`,
/// `Mountain Bike Ride`, `Gravel Ride` → ride ; `Walk` → walk ; `Hike` → hike ; inconnu → walk.
/// Les libellés français d'une archive en français (`Course à pied`, `Vélo`, `Marche`,
/// `Randonnée`…) donnent le même résultat.
Sport sportFromStravaType(String type) {
  throw UnimplementedError();
}
