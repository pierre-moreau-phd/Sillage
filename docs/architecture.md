# Sillage — architecture et contrat entre les lots

## Principes

- Couches : `lib/domain/` (Dart pur, aucun import Flutter ni `dart:ui`, testé par `flutter test test/domain`),
  `lib/data/` (stockage), `lib/record/` (GPS et enregistrement), `lib/ui/` (écrans).
- Imports permis : `ui → record, data, domain` ; `record → data, domain` ; `data → domain` ; `domain → rien`.
- Identifiants en anglais, commentaires et textes en français ; textes de l'interface dans les ARB (`lib/ui/l10n/`).
- Couleurs et tailles seulement dans `lib/ui/tokens.dart`. Fichiers de 300 lignes au plus.
- Toute dépendance est listée ci-dessous avec sa raison. Unités internes : mètres, secondes, degrés, UTC.
- « Fini » = `dart format`, `dart analyze --fatal-infos`, `flutter test` au vert.

## Dépendances

| Paquet | Raison |
| --- | --- |
| `geolocator` | Position GPS, flux en service de premier plan Android (écran éteint). |
| `flutter_map`, `latlong2` | Carte OSM, tracé, couches dessinées (chaleur, segments). |
| `sqflite`, `path_provider` | Base locale et dossier des tracés. |
| `file_picker`, `share_plus` | Import de fichiers et du dossier d'archive ; export GPX et sauvegarde. |
| `permission_handler` | Autorisation des notifications (Android 13+) pour le service de premier plan. |
| `intl`, `flutter_localizations` | Dates, nombres, textes français. |

Le développeur de S0 vérifie les versions actuelles et note ici tout écart. Aucune autre dépendance sans raison
écrite. FIT, TCX, GPX : lecteurs écrits dans `domain/` (Dart pur, `dart:convert` et `dart:io` `GZipCodec`).

## Domaine (`lib/domain/`) — contrat

```dart
enum Sport { run, ride, walk, hike }

class TrackPoint {           // un point GPS
  final DateTime time;       // UTC
  final double lat, lon;     // degrés WGS84
  final double? ele;         // m, altitude GPS ou fichier
  final double? accuracy;    // m, précision horizontale (null si importé)
  final int? hr;             // battements/min si le fichier en contient
}

class TimeRange { final DateTime start, end; }

class Activity {
  final String id;           // aléatoire, 16 caractères hexadécimaux
  final Sport sport;
  final String name;
  final DateTime start;      // UTC = time du premier point
  final List<TrackPoint> points;    // nettoyés (cleanTrack), dans l'ordre du temps
  final List<TimeRange> pauses;     // pauses manuelles
  final String source;       // 'record' | 'gpx' | 'tcx' | 'fit'
}

class Split { final int index; final double meters; final double seconds; final double? eleDelta; }

class ActivityStats {
  final double distance;        // m
  final double elapsed;         // s, du premier au dernier point
  final double moving;          // s, hors pauses manuelles et pause automatique
  final double avgSpeed, maxSpeed;  // m/s ; avg = distance / moving ; max lissée sur 10 s
  final double? elevationGain, elevationLoss;  // m, hystérésis 3 m ; null sans altitude
  final int? avgHr, maxHr;
  final List<Split> splits;     // par kilomètre, le dernier partiel
  final Map<int, double> bestEfforts;  // distance cible (m) → meilleur temps (s) dans l'activité
  final List<(double distance, double ele)> elevationProfile; // ≤ 300 points
  final List<(double distance, double speed)> speedProfile;   // ≤ 300 points, lissé
}

// Nettoyage : retire précision > 25 m, sauts de vitesse impossibles pour le sport, doublons de temps.
List<TrackPoint> cleanTrack(List<TrackPoint> raw, Sport sport);

ActivityStats computeStats(Activity a, {bool autoPause = true});

// Distances des records : course et marche 400, 1000, 1609, 5000, 10000, 21097, 42195 ;
// vélo 5000, 10000, 20000, 40000, 100000 ; randonnée 1000, 5000, 10000.
List<int> bestEffortTargets(Sport s);

// Pause automatique : vitesse sous un seuil par sport (course 0,8 m/s, vélo 1,5, marche et rando 0,4)
// pendant au moins 5 s → temps non compté.

class LiveTracker {          // statistiques en direct pendant l'enregistrement
  LiveTracker(Sport sport, {bool autoPause = true});
  void add(TrackPoint p);    // point brut ; filtre lui-même
  void pause(DateTime at); void resume(DateTime at);
  LiveSnapshot get snapshot; // distance, moving, elapsed, vitesse actuelle (lissée 10 s), allure,
                             // dénivelé positif, autoPaused, dernier point, nombre de points
  List<TrackPoint> get points; List<TimeRange> get pauses;
}

class Segment { final String id; final String name; final Sport sport;
                final List<(double lat, double lon)> path; final double length; }
Segment segmentFromActivity(Activity a, int startIndex, int endIndex, String name);

class SegmentEffort { final String segmentId, activityId; final int startIndex, endIndex;
                      final DateTime start; final double seconds; }
// Passage : départ et arrivée à moins de 25 m, dans le bon sens, tracé à moins de 30 m du segment
// sur au moins 90 % de sa longueur. Plusieurs passages possibles dans une activité.
List<SegmentEffort> findEfforts(Segment s, Activity a);

class PersonalRecord { final Sport sport; final int target; final double seconds;
                       final String activityId; final DateTime date; }
// Meilleur temps par sport et distance cible sur toutes les activités.
List<PersonalRecord> personalRecords(Iterable<(Activity, ActivityStats)> all);

class WeekTotal { final DateTime weekStart; final double distance, moving, elevationGain; final int count; }
List<WeekTotal> weeklyTotals(Iterable<ActivitySummary> all, {int weeks = 12, required DateTime now});

// Carte de chaleur : grille Web Mercator au niveau de zoom donné ; un tracé compte une fois par cellule.
class HeatGrid { final int zoom; final Map<int, int> counts; int get max; }
HeatGrid buildHeat(Iterable<List<(double lat, double lon)>> tracks, {int zoom = 16});

// Formats
Activity parseGpx(String xml); Activity parseTcx(String xml); Activity parseFit(Uint8List bytes);
String toGpx(Activity a);
// Archive Strava : activities.csv → nom, sport, fichier pour chaque activité.
List<StravaArchiveEntry> parseStravaActivitiesCsv(String csv);
Sport sportFromStravaType(String type);   // Run, Ride, Walk, Hike, VirtualRide… ; inconnu → walk
```

`ActivitySummary` = id, sport, name, start, distance, moving, elevationGain, avgSpeed (ce que la liste affiche).
Les lecteurs lèvent `FormatException` avec un message clair ; un fichier sans point GPS est refusé.

## Données (`lib/data/`)

- SQLite (`sqflite`) : tables `activities` (résumé + statistiques sérialisées en JSON), `segments`,
  `segment_efforts`, `settings`. Migrations numérotées.
- Tracé de chaque activité dans `tracks/<id>.trk` (binaire compact : temps, lat, lon, ele, précision, fc).
- `ActivityRepository` : `list()`, `load(id)`, `save(activity)` (calcule et range les statistiques, cherche les
  passages sur segments), `rename`, `delete`, `changes` (Stream).
- `SegmentRepository` : `create`, `list`, `efforts(segmentId)`, `delete` ; à la création, recherche dans toutes
  les activités existantes.
- Sauvegarde : un seul fichier `.sillage` (zip : base + tracés) ; restauration qui remplace après confirmation.
- Import : fichiers isolés ou dossier d'archive Strava ; doublons écartés (même départ à 60 s près et même
  sport) ; rapport « importées / ignorées / en erreur ».

## Enregistrement (`lib/record/`)

- `RecorderService` : états `idle`, `recording`, `paused` ; `start(sport)`, `pause()`, `resume()`,
  `finish() → Activity`, `discard()` ; `snapshots` (Stream de `LiveSnapshot`).
- `geolocator` en service de premier plan Android (notification « Sillage enregistre »), intervalle 1 s,
  précision maximale. Le service démarre alors que l'application est au premier plan : pas d'autorisation de
  localisation en arrière-plan.
- Journal : chaque point est ajouté à `recording.journal` ; au lancement, un journal présent propose
  « Reprendre la sortie interrompue » ou « L'enregistrer telle quelle ».
- Outil d'essai : `tool/rejouer_gpx.sh <fichier.gpx>` envoie les points à l'émulateur (`adb -s emulator-5554
  emu geo fix`) au rythme de leurs horodatages.

## Interface (`lib/ui/`)

Barre du bas : **Enregistrer**, **Activités**, **Progrès**. Réglages depuis Progrès (icône en haut).
Écrans : enregistrement (avant, pendant, fin), liste, détail, création de segment (choisir début et fin sur le
tracé), segments (liste, détail), records, carte de chaleur, import, réglages.

## Identité

- Police Space Grotesk (la même que Mollo), chiffres tabulaires pour le chrono et les mesures.
- Fond blanc cassé `#F7F8F6`, encre `#13212A`, couleur principale vert d'eau profond `#0E7C74`, tracé magenta
  `#C2185B` (lisible sur la carte OSM), alerte `#B3261E`. Thème sombre : même idée de nuit.
- Gros chiffres pendant l'enregistrement ; ailleurs, peu de blocs, détail replié.

## Tests et outils

- `test/domain/` : valeurs de référence ; fichiers d'exemple dans `test/fixtures/` (écrits à la main ou générés
  par `tool/`). Un FIT et un TCX réalistes, générés par un script de l'outil, pas copiés d'un tiers.
- `tool/parcours.dart` : génère des sorties synthétiques (boucle, aller-retour, passages répétés d'un segment)
  pour les tests et l'émulateur.
- Émulateur : toujours `adb -s emulator-5554`.
