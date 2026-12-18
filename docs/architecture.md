# Sillage — architecture et contrat entre les lots

## Principes

- Couches : `lib/domain/` (Dart pur, aucun import Flutter ni `dart:ui`, testé par `flutter test test/domain`),
  `lib/data/` (stockage), `lib/record/` (GPS et enregistrement), `lib/ui/` (écrans).
- Imports permis : `ui → record, data, domain` ; `record → data, domain` ; `data → domain` ; `domain → rien`.
- Identifiants en anglais, commentaires et textes en français ; textes de l'interface dans les ARB (`lib/ui/l10n/`).
- Couleurs seulement dans `lib/ui/tokens.dart`, tailles dans `lib/ui/sizes.dart` (exporté par le premier). Fichiers de 300 lignes au plus.
- Toute dépendance est listée ci-dessous avec sa raison. Unités internes : mètres, secondes, degrés, UTC.
- « Fini » = `dart format`, `dart analyze --fatal-infos`, `flutter test` au vert.

## Dépendances

| Paquet | Version (S0) | Raison |
| --- | --- | --- |
| `geolocator` | 14.1.2 (Android 5.2.1) | Position GPS, flux en service de premier plan Android (écran éteint). |
| `flutter_map`, `latlong2` | 8.4.0, 0.10.1 | Carte OSM, tracé, couches dessinées (chaleur, segments). |
| `http` | 1.6.0 (déjà là en dépendance indirecte, par `flutter_map`) | Client des tuiles OSM limité à 2 connexions (`OsmTiles`) : sans limite, les recherches DNS bloquées sans Internet prennent tous les ports d'entrées-sorties de `dart:io` et bloquent les fichiers. |
| `sqflite`, `path_provider` | 2.4.2+1, 2.1.6 | Base locale et dossier des tracés. |
| `file_picker`, `share_plus` | 13.6.0, 13.3.1 | Import de fichiers et du dossier d'archive ; export GPX et sauvegarde. |
| `permission_handler` | 12.0.3 (Android 13.0.1) | Autorisation des notifications (Android 13+) pour le service de premier plan. |
| `intl`, `flutter_localizations` | 0.20.2, SDK | Dates, nombres, textes français. |
| `archive` | 4.7.1 (déjà là en dépendance indirecte) | Fichier de sauvegarde `.sillage` (zip, écrit et lu en flux depuis le disque). `dart:io` sait compresser (`GZipCodec`) mais pas lire ni écrire un zip ; le format zip garde la sauvegarde ouvrable à la main. |
| `flutter_secure_storage` | 11.2.0 (S3c) | Coffre Android pour la clé personnelle Garmin : la valeur est chiffrée par une clé du Keystore Android (RSA OAEP + AES-GCM) et ne va jamais dans SQLite ni dans la sauvegarde `.sillage`. Version 11 : extension Android en Java (rien à changer à AGP 8.11 ni à Kotlin), minSdk 24 comme Sillage. Ses fichiers `SharedPreferences` sont exclus des sauvegardes Android (`res/xml/backup_rules.xml`, `data_extraction_rules.xml`) : la clé ne quitte pas le téléphone, et une copie restaurée ailleurs serait illisible (clé Keystore absente). |
| `flutter_lints` (dév.) | 6.0.0 | Règles d'analyse. |
| `sqflite_common_ffi` (dév.) | 2.4.0+3 | Tests de la couche données sur une vraie base SQLite, sur l'ordinateur (sans téléphone). |

Aucune autre dépendance sans raison écrite. FIT, TCX, GPX : lecteurs écrits dans `domain/` (Dart pur,
`dart:convert` et `dart:io` `GZipCodec`). Le paquet `xml` est présent en dépendance indirecte mais pas déclaré :
l'utiliser demande de l'ajouter ici avec sa raison.

### Versions et points d'attention (S0, 09-12)

- **Plafond de l'outil** : Flutter 3.41.1 / Dart 3.11. Les dernières versions de `geolocator` (14.2), `sqflite`
  (2.4.6) et `permission_handler` (13.1) exigent Flutter 3.44 / Dart 3.12 : on garde les dernières compatibles.
- **`permission_handler` 12.0.3, pas 13.0.2** : `permission_handler_android` 14.x est écrit pour le plugin
  Android Gradle 9 (Kotlin intégré) et ne compile pas avec le gabarit Flutter 3.41 (AGP 8.11.1, Kotlin 2.2.20).
  La 12.0.3 (Android 13.0.1) compile et couvre `Permission.notification`. À revoir en passant à AGP 9.
- **Android** : `minSdk` 24 (plancher de `permission_handler`, défaut de Flutter 3.41) ; `compileSdk` et
  `targetSdk` 36. Le paquet `geolocator_android` déclare lui-même le service `GeolocatorLocationService`
  (`foregroundServiceType="location"`) mais **plus** la permission `FOREGROUND_SERVICE_LOCATION` depuis
  5.1.1+1 (le README de `geolocator` dit l'inverse, il est en retard) : le manifeste de Sillage la déclare.
  Il ne déclare pas non plus `WAKE_LOCK`, exigée par `enableWakeLock` : sans elle, l'ouverture du flux
  échoue côté Android, l'erreur ne parvient pas au flux Dart et aucun point n'arrive.
  Pas d'`ACCESS_BACKGROUND_LOCATION`.
- **`geolocator`, essais sur l'émulateur (API 36)** :
  - flux avec `ForegroundNotificationConfig` : le service tourne bien au premier plan, type `location` ;
  - lancer le flux dès le démarrage de l'application échoue (« Location background service has not started
    correctly ») : le service du paquet n'est pas encore lié ; le lancer sur une action (« Départ ») suffit ;
  - avec le fournisseur Google (par défaut), l'émulateur répond « The location service on the device is
    disabled » ; avec `AndroidSettings(forceLocationManager: true)` les positions arrivent ;
  - attention (essai S2) : avec `forceLocationManager`, `geolocator_android` 5.2.1 écoute le fournisseur
    **`fused`** d'Android dès Android 12 s'il est actif (`LocationManagerClient.determineProvider`), pas `gps` ;
    le paquet ne permet pas de choisir `gps`. Sur l'émulateur, ce fournisseur retient la position quand le GPS
    simulé annonce une vitesse nulle (`geo fix` sans vitesse) : elle n'avançait que par sauts toutes les 7 à
    14 s et la pause automatique coupait le chrono. `tool/rejouer_gpx.sh` envoie donc la vitesse de chaque
    point ; les positions arrivent alors à 1 Hz, régulières. Sur téléphone, à surveiller (lissage du `fused`
    face au GPS brut) ;
  - **altitude figée par le `fused` sur l'émulateur** (essai S2) : montée simulée de +20 m, le fournisseur `gps`
    d'Android suit (67,6 m) mais le `fused` reste vers 48,7 m ; sur le 1 km (46,7 à 52,1 m), l'application ne
    reçoit que 0,8 m d'écart en tout. D'où un D+ à 0 sur l'émulateur (le domaine donne 3,1 m sur le fichier) :
    ni l'hystérésis ni le calcul. **À vérifier sur un vrai téléphone** ; si le `fused` y lisse aussi l'altitude,
    il faudra écouter `gps` directement (petit code natif, `geolocator` ne le permet pas) ;
  - Android 14+ : `Position.altitude` est l'altitude au-dessus du niveau de la mer (le paquet la préfère quand
    elle existe). Sur l'émulateur, l'altitude envoyée par `geo fix` est ellipsoïdale : l'application lit environ
    44 m de moins à Paris ; le dénivelé n'en est pas changé.
- **`flutter_map` 8.4** : cache des tuiles **intégré et actif par défaut** (`BuiltInMapCachingProvider`, pour
  `NetworkTileProvider`) : fichiers dans le dossier de cache de la plateforme (que le système peut vider),
  1 Go au plus par défaut, fraîcheur selon les en-têtes HTTP. Aucune dépendance de cache à ajouter. Passer
  `userAgentPackageName: 'com.peetstudio.sillage'` à `TileLayer` (en-tête demandé par OSM). Attribution : les
  nouveaux `SimpleAttributionLayer` / `ExpandableAttributionLayer` (les anciens widgets sont dépréciés, donc
  refusés par `--fatal-infos`). Un `PlaceholderGridLayer` sert de fond par défaut sans réseau.
  Chaque carte crée **une** source `OsmTiles` (`lib/ui/map_tiles.dart`) dans son état et la ferme :
  un `TileLayer` sans fournisseur en recrée un, avec son client HTTP, à chaque reconstruction.
  Essai S2 (émulateur relié à un Wi-Fi sans Internet) : les recherches DNS des tuiles restaient
  bloquées plusieurs minutes, occupaient les 32 ports d'entrées-sorties de `dart:io` (32 fils
  `DartWorker` comptés) et l'écriture du tracé attendait derrière elles : « Enregistrer » ne
  finissait pas. D'où 2 connexions au plus, et des entrées-sorties synchrones pour les tracés.
- **Taille** : l'APK de débogage pèse environ 150 Mo (noyau Dart de débogage) ; l'APK de publication arm64,
  16 Mo (S0), 21,3 Mo à S3c.

## Domaine (`lib/domain/`) — contrat

Le contrat est **en code** depuis S0 : `lib/domain/` (signatures exactes, corps `throw UnimplementedError()`,
règles en `///`), tout exporté par `lib/domain/domain.dart`. En cas d'écart, le code fait foi ; toute précision se
reporte ici. Fichiers : `sport.dart`, `models.dart`, `geo.dart`, `stats.dart`, `live.dart`, `segments.dart`,
`records.dart`, `totals.dart`, `heat.dart`, `formats/` (gpx, tcx, fit, strava_archive, activity_file) ;
`equality.dart`, `json.dart` et tout `src/` sont internes (non exportés). La doc `///` est obligatoire dans
`lib/domain/` (`public_member_api_docs`, via `lib/domain/analysis_options.yaml`). Les corps sont écrits (S1) ;
leurs précisions sont dans « Domaine — précisions de S1 » ci-dessous.

```dart
enum Sport { run, ride, walk, hike, other }   // + autoPauseSpeed (m/s) et maxPlausibleSpeed (m/s) par sport
                                              // other « Autre » (S5) : 0,4 m/s et 60 m/s, seuils permissifs

class TrackPoint {           // un point GPS
  final DateTime time;       // UTC
  final double lat, lon;     // degrés WGS84
  final double? ele;         // m, altitude GPS ou fichier
  final double? accuracy;    // m, précision horizontale (null si importé)
  final int? hr;             // battements/min si le fichier en contient
}

class TimeRange { final DateTime start, end; double get seconds; }

class Activity {
  final String id;           // aléatoire, 16 caractères hexadécimaux : newId()
  final Sport sport;
  final String name;         // vide si le fichier importé n'en a pas (l'appelant en choisit un)
  final DateTime start;      // UTC = time du premier point
  final List<TrackPoint> points;    // nettoyés (cleanTrack), dans l'ordre du temps, jamais vide
  final List<TimeRange> pauses;     // pauses manuelles
  final String source;       // ActivitySource.record | gpx | tcx | fit
  Activity copyWith({String? name, Sport? sport});
}
String newId();              // 16 caractères hexadécimaux aléatoires (activités et segments)

// Distances : haversine, rayon 6 371 008,8 m (rayon moyen WGS84).
double distanceMeters(double lat1, double lon1, double lat2, double lon2);

class Split { final int index; final double meters; final double seconds; final double? eleDelta; }

class ActivityStats {        // toJson / fromJson
  final double distance;        // m
  final double elapsed;         // s, du premier au dernier point
  final double moving;          // s, hors pauses manuelles et pause automatique
  final double avgSpeed, maxSpeed;  // m/s ; avg = distance / moving ; max : meilleure moyenne sur 30 s
  final double? elevationGain, elevationLoss;  // m, hystérésis 3 m ; null sans altitude
  final int? avgHr, maxHr;
  final List<Split> splits;     // par kilomètre, le dernier partiel ; temps = temps de déplacement
  final Map<int, double> bestEfforts;  // distance cible (m) → meilleur temps (s) ; cibles atteintes seules
  final List<(double distance, double ele)> elevationProfile; // ≤ 300 points
  final List<(double distance, double speed)> speedProfile;   // ≤ 300 points, lissé
}

// Nettoyage : retire précision > 25 m (maxAccuracy), sauts plus rapides que sport.maxPlausibleSpeed (course 12,
// vélo 30, marche et rando 5 m/s), doublons de temps (le premier est gardé).
List<TrackPoint> cleanTrack(List<TrackPoint> raw, Sport sport);

ActivityStats computeStats(Activity a, {bool autoPause = true});

// Pause manuelle : aucun point gardé pendant la pause ; l'écart entre le dernier point avant et le premier
// après ne compte ni en distance ni en temps de déplacement.
// Pause automatique : vitesse sous sport.autoPauseSpeed (course 0,8 m/s, vélo 1,5, marche et rando 0,4)
// pendant au moins 5 s (autoPauseMinSeconds) → temps non compté.

// Distances des records : course et marche 400, 1000, 1609, 5000, 10000, 21097, 42195 ;
// vélo 5000, 10000, 20000, 40000, 100000 ; randonnée 1000, 5000, 10000.
List<int> bestEffortTargets(Sport s);

class LiveSnapshot {         // const empty = tout à zéro
  final double distance, moving, elapsed;  // m, s, s (elapsed : du premier point au dernier événement)
  final double speed;        // m/s, lissée 10 s
  double? get pace;          // s/km = 1000 / speed ; null à l'arrêt
  final double? elevationGain;             // null tant qu'aucun point n'a d'altitude
  final bool autoPaused;
  final TrackPoint? lastPoint;
  final int pointCount;
}

class LiveTracker {          // statistiques en direct pendant l'enregistrement
  LiveTracker(Sport sport, {bool autoPause = true});
  void add(TrackPoint p);    // point brut ; filtre lui-même (règles de cleanTrack) ; ignoré pendant une pause
  void pause(DateTime at); void resume(DateTime at);
  LiveSnapshot get snapshot;
  List<TrackPoint> get points;
  List<TimeRange> get pauses; // terminées seulement : finir en pause → resume() d'abord
}                            // rejouer les mêmes appels redonne le même état (reprise par le journal)

class Segment {              // toJson / fromJson
  final String id; final String name; final Sport sport;
  final List<(double lat, double lon)> path; final double length; }
// Indices inclus ; RangeError si hors limites ou startIndex >= endIndex.
Segment segmentFromActivity(Activity a, int startIndex, int endIndex, String name);

class SegmentEffort {        // toJson / fromJson
  final String segmentId, activityId; final int startIndex, endIndex;
  final DateTime start; final double seconds; }   // seconds = temps écoulé, pauses comprises, à 1 s près
// Passage : départ et arrivée à moins de 25 m, dans le bon sens, tracé à moins de 30 m du segment
// sur au moins 90 % de sa longueur. Plusieurs passages possibles dans une activité. Même sport seulement.
List<SegmentEffort> findEfforts(Segment s, Activity a);

class PersonalRecord { final Sport sport; final int target; final double seconds;
                       final String activityId; final DateTime date; }
// Meilleur temps par sport et distance cible ; tri par sport puis distance ; à égalité, la plus ancienne.
List<PersonalRecord> personalRecords(Iterable<(Activity, ActivityStats)> all);

class ActivitySummary { … }  // toJson / fromJson ; ActivitySummary.of(Activity, ActivityStats)
class WeekTotal { final DateTime weekStart; final double distance, moving, elevationGain; final int count; }
// Semaines du lundi au dimanche, heure locale ; la plus ancienne d'abord, la dernière contient now ;
// semaines vides présentes : toujours `weeks` éléments.
List<WeekTotal> weeklyTotals(Iterable<ActivitySummary> all, {int weeks = 12, required DateTime now});

// Carte de chaleur : cellule = tuile Web Mercator (x, y) au niveau zoom (numérotation OSM) ;
// clé = x * 2^zoom + y (HeatGrid.keyOf, cellOf) ; un tracé compte une fois par cellule ; les cellules
// traversées entre deux points consécutifs comptent aussi.
class HeatGrid { final int zoom; final Map<int, int> counts; int get max; }
HeatGrid buildHeat(Iterable<List<(double lat, double lon)>> tracks, {int zoom = 16});

// Formats (activité rendue : id neuf, points nettoyés, sport du fichier sinon walk, nom du fichier sinon vide)
// sport, s'il est fourni, prime sur celui du fichier (nettoyage et Activity.sport) — ajout S1, voir plus bas.
Activity parseGpx(String xml, {Sport? sport}); Activity parseTcx(String xml, {Sport? sport});
Activity parseFit(Uint8List bytes, {Sport? sport});
String toGpx(Activity a);    // relu par parseGpx : mêmes points, nom et sport
// .gpx, .tcx, .fit, éventuellement .gz (GZipCodec) ; extension sans casse ; inconnue → FileFormatException(unsupported).
Activity parseActivityFile(String fileName, Uint8List bytes, {Sport? sport});
// Archive Strava : activities.csv → nom, sport, fichier, date pour chaque activité qui a un fichier.
class StravaArchiveEntry { final String name; final Sport sport; final String path; final DateTime date; }
List<StravaArchiveEntry> parseStravaActivitiesCsv(String csv);
Sport sportFromStravaType(String type);   // Run, Ride, Walk, Hike, VirtualRide… (et libellés français) ;
                                          // inconnu ou vide → other (S5, jamais walk)
```

`ActivitySummary` = id, sport, name, start, distance, moving, elevationGain, avgSpeed (ce que la liste affiche).
Les lecteurs lèvent `FileFormatException` (code `FileError`, détail technique jamais affiché, S5b) ; un
fichier sans point GPS est refusé.
JSON : dates en ISO 8601 UTC, sport par son nom, paires en `[a, b]`, clés de `bestEfforts` en texte.

### Domaine — précisions de S1

- S3c : `NoTrackException` (`file_error.dart` depuis S5b, `FileFormatException` de code `noPosition`) : levée par le
  lecteur FIT quand le fichier a des points d'activité mais aucune position (tapis, salle, musculation).

Seul écart de signature : le paramètre nommé `{Sport? sport}` des quatre lecteurs (décision du chef de projet,
proposée par S2). Un fichier de l'archive Strava sans type de sport est lu avec le sport de `activities.csv`,
pas avec le plafond de vitesse de la marche (5 m/s) : `parseActivityFile(e.path, bytes, sport: e.sport)`.

Fichiers internes (`lib/domain/src/`) : `track_filter.dart` (règles de `cleanTrack`, partagées avec le direct),
`track_accumulator.dart` (cœur incrémental partagé par `computeStats` et `LiveTracker` : mêmes chiffres par
construction), `stats_compute.dart`, `segment_match.dart`, `xml_lite.dart` (lecteur XML minimal, sans
dépendance), `fit_decoder.dart`, `csv.dart`, `text_values.dart` (sports et dates des fichiers),
`import_guard.dart`.

- **Nettoyage** : retire aussi les coordonnées impossibles ; trie par temps (stable) ; sauts mesurés depuis le
  dernier point gardé.
- **Pause automatique** : au point i, déplacement à vol d'oiseau depuis le dernier point d'au moins 5 s plus ancien
  (sans traverser une pause manuelle). Sous le seuil du sport, les segments de cette fenêtre sont lents, sauf
  ceux plus rapides que deux fois le seuil. Une suite de segments lents sort du temps de déplacement dès qu'elle
  dure 5 s : un arrêt de 4 s compte. Distance : comptée même en pause automatique (règle du contrat).
- **Vitesse lissée** : distance sur les 10 dernières secondes de temps actif (écoulé moins les pauses manuelles).
  La vitesse max ne prend que des fenêtres pleines.
- **Dénivelé** : moyenne glissante des 5 dernières altitudes, puis hystérésis de 3 m. Le lissage repart de zéro
  après une pause manuelle.
- **Kilomètres** : passage interpolé dans le segment qui franchit le kilomètre ; temps = déplacement ;
  `eleDelta` sur l'altitude lissée, **null** si aucune altitude n'est mesurée après le début du kilomètre (S5) ;
  dernier partiel omis s'il fait moins de 1 m.
- **Meilleurs efforts** : **temps écoulé** (pauses comprises, comme les segments) ; fenêtre glissante sur la
  distance cumulée, extrémités interpolées, O(n) par distance cible.
- **Profils** : rééchantillonnés à pas de distance régulier (300 points au plus) ; altitude lissée.
- **Direct** : un point daté d'avant la dernière reprise est ignoré. Le premier point après une reprise n'est pas
  comparé au dernier d'avant la pause : un déplacement pendant la pause est permis. Une pause datée d'avant le
  dernier point commence à ce point, et une pause de durée nulle est ignorée. `autoPaused` est vrai dans une
  suite lente d'au moins 5 s ; la vitesse vaut alors 0, comme en pause manuelle. Chaque appel coûte O(1)
  amorti ; `points` et `pauses` sont des vues sans copie.
- **Segments** : on repère les visites des zones de départ et d'arrivée (segments du tracé à moins de 25 m).
  Instant (S5, `segment_match.dart`) : franchissement de la ligne perpendiculaire au segment (direction prise
  sur ses 20 premiers ou derniers mètres), dans le sens du segment, par un pas franc (à moins de 15° et plus
  rapide que le seuil d'arrêt du sport), temps interpolé ; au départ le dernier franchissement de la visite
  (attente au feu exclue), à l'arrivée le premier (photo au sommet exclue). À défaut (tracé qui rejoint le
  segment de côté), passage au plus près, cherché seulement dans la partie en mouvement de la visite. Une arrivée est appariée au départ en attente le
  plus récent dont le tracé intermédiaire couvre le segment : échantillons tous les 5 m au plus, couverts **dans
  l'ordre** à moins de 30 m, pour au moins 90 % d'entre eux. Le sens est donc vérifié. `seconds` est interpolé,
  pas arrondi.
- **Chaleur** : Web Mercator (latitude bornée à ±85,05°) ; cellules traversées par l'algorithme d'Amanatides et
  Woo ; `RangeError` si le zoom n'est pas entre 0 et 24.
- **GPX** : lit `type` (libellés usuels et types numériques des anciens GPX de Strava) et le cardio `extensions/…/hr`.
  Les coupures entre `trkseg` ne deviennent pas des pauses : elles marquent aussi des pertes de signal.
  `toGpx` écrit un `trkseg` par partie entre deux pauses, des nombres au plus court (sans exposant) et les
  millisecondes si elles existent.
- **TCX** : lit le premier `Activity`, tous ses `Lap` et `Track` ; un `Trackpoint` sans `Position` est ignoré.
- **FIT** : décodeur générique conforme au protocole (en-tête de 12 ou 14 octets, CRC d'en-tête et de fichier
  vérifiés, 0 toléré, fichiers enchaînés, types locaux redéfinis, deux boutismes, horodatage compressé, champs
  développeur sautés, sentinelles invalides omises). `record` : position, `enhanced_altitude` sinon `altitude`,
  cardio ; la vitesse n'est pas gardée, car `TrackPoint` n'a pas de champ pour elle. Sport : premier `session`,
  sinon `sport` ; sport puis sous-sport. Chaque arrêt du chrono (`event` timer stop ou stop_all, manuel ou
  automatique sur la montre) suivi d'un start devient une pause, et ses points sont retirés. **Une sortie sans
  aucune position (tapis, salle) est refusée** : en V1, une activité a toujours un tracé.
- **Archive Strava** : une colonne en double compte à sa première occurrence. Dates acceptées : anglais
  `Dec 9, 2026, 7:30:00 AM` (espace insécable toléré), français `9 déc. 2026, 07:30:00`, ISO. Une date
  illisible lève `FileFormatException(csvDate)`.
- **Robustesse** : chaque lecteur convertit toute autre erreur en `FileFormatException(corrupt)` (`import_guard.dart`). Des
  tests coupent et corrompent les fichiers (FIT avec CRC à 0 compris) ; en pratique, le décodeur FIT et le lecteur
  XML ne lèvent d'eux-mêmes que des `FormatException`.

## Données (`lib/data/`)

Tout vit dans le dossier documents de l'application (`SillageStore`) : `sillage.db`, `tracks/`,
`recording.journal`.

- SQLite (`sqflite`) : tables `activities` (résumé en colonnes + `stats` = `ActivityStats` en JSON, `pauses` en
  JSON `[[débutMs, finMs], …]`, `start` en ms UTC), `segments` (tracé en JSON), `segment_efforts` (supprimés avec
  leur segment ou leur activité), `settings` (clé → texte). Migrations numérotées dans `data/migrations.dart`
  (`PRAGMA user_version` = nombre de migrations ; on n'édite jamais une migration publiée).
- Tracé de chaque activité dans `tracks/<id>.trk`, écrit de façon atomique (`.tmp` vidé sur disque puis
  renommé). Format binaire version 1, documenté dans `data/track_codec.dart` : en-tête `SLTK` + version + nombre
  de points + t0, puis par point des deltas en varints (temps en ms, position en 1e-7 degré ≈ 1 cm, altitude et
  précision en cm, fréquence cardiaque) ; 9 à 12 octets par point à 1 Hz.
- `ActivityRepository` : `list()` (résumés, du plus récent au plus ancien), `count()`, `load(id)`, `stats(id)`,
  `efforts(id)`, `save(activity)`, `rename`, `delete`, `changes` (Stream). `save` encode le tracé, le relit
  (statistiques calculées sur les points tels qu'ils seront relus), calcule les statistiques (pause automatique
  selon les réglages) et range les passages sur les segments du même sport, hors du fil de l'interface
  (`Isolate.run`).
- `SegmentRepository` : `create(activity, début, fin, nom)` (cherche les passages dans toutes les activités du
  même sport, en isolat), `list`, `get`, `efforts(segmentId)` (du plus rapide au plus lent), `rename`, `delete`.
- `SettingsRepository` : `lastSport`, `autoPause` (vraie par défaut), sur `KeyValueStore` (table `settings`, ou
  mémoire dans les tests).
- Sauvegarde (`BackupService`) : un seul fichier `.sillage` = zip de `sillage.json` (format 1, version du schéma,
  date, nombre d'activités), `sillage.db` et `tracks/*.trk`. `inspect` lit la description ; `restore` extrait dans
  un dossier temporaire, ouvre et migre la base extraite, puis échange les fichiers base fermée : tout est
  remplacé, ou rien en cas d'erreur. Sauvegarde d'une version plus récente, fichier qui n'est pas un zip Sillage,
  chemins suspects : refusés ou ignorés. La confirmation est à la charge de l'écran (S3b).
- Import (`ActivityImporter`) : `importFiles(fichiers)` et `importStravaArchive(dossier)` (`activities.csv` +
  fichiers cités ; nom et sport du CSV, le sport passé au lecteur avant le nettoyage). Chaque fichier est lu,
  décodé et préparé dans un autre isolat. Doublons (même sport, départ à 60 s près, y compris dans le même lot)
  ignorés. Rapport `ImportReport` : `imported`, `skipped`, `issues` (fichier, `ImportIssueKind`, détail du
  lecteur, code `FileError`) ; l'écran traduit le type et le code par les ARB. Nom vide : l'appelant fournit `defaultName`.
- Meilleurs temps passés (S3a, `data/effort_history.dart`) : `bestEffortsBefore(sport, avant)` (extension de
  `ActivityRepository`) rend le meilleur temps par distance cible des activités du sport parties avant une date.
  SQLite ne renvoie que le morceau `"bestEfforts":{…}` de la colonne `stats` (les profils pèsent environ 25 Ko
  par activité : 25 Mo par le canal de `sqflite` pour 1 000 activités sinon) ; si ce découpage échoue, la ligne
  est relue en entier. `brokenRecords(miens, avant)` : distances battues strictement, ou atteintes pour la
  première fois (même règle d'égalité que `personalRecords`). `personalBests()` (S3b) : les records par sport et
  distance de toutes les activités, par le même découpage (`personalRecords` du domaine, nourri de résumés
  réduits) ; sert à l'écran Records.
- Carte de chaleur (S3b, `data/heat_data.dart`) : `HeatData.grids()` rend une `HeatGrid` par sport présent, au
  zoom 18 (cases d'environ 100 m à Paris). Calcul dans un autre isolat ; les tracés sont lus un par un et décodés
  par `decodeTrackPath` (`track_codec.dart` : positions seules, temps, altitude et précision sautés) ; un tracé
  manquant ou illisible est ignoré. « Tous les sports » = somme des grilles, faite par l'écran.
- Archive de compte Strava en zip (S3b, `data/strava_zip.dart`) : `extractStravaZip(zip, dossier)` lit le zip en
  flux dans un autre isolat et n'extrait que `activities.csv` (le moins profond sert de racine : archive rangée
  dans un dossier acceptée) et les fichiers directs de `activities/` ; noms suspects (`..`, sous-dossiers,
  fichiers cachés) ignorés. Refus traduits par l'écran : `notZip` (pas un zip, ou zip vide), `noCsv`.
- `ActivityImporter.importBytes(nom, octets, …)` (S3c) : import d'un fichier déjà en mémoire (FIT téléchargé de
  Garmin), même chemin que `importFiles` (isolat, doublons, rapport). Types d'erreur ajoutés : `unavailable`
  (fichier Garmin introuvable), `unsupported` (fichier partagé qui n'est ni GPX, ni TCX, ni FIT), `noTrack`
  (fichier sans aucune position : `NoTrackException` du domaine).

### Garmin (S3c, `data/garmin/`, décision 003)

- `GarminApi` (`garmin_api.dart`) : client HTTP injectable (`http.Client`), 30 s par requête.
  - Échange : `POST /personalapitoken-service/personal-api/personal-api-key/token`, en-tête
    `Authorization: ApiKey <clé>` ; réponse = un JWT en texte brut, dont on lit `exp`.
  - Liste : `GET /activitylist-service/activities/search/activities?start=&limit=&startDate=AAAA-MM-JJ&sortOrder=asc`
    (tableau JSON de résumés, vide à la fin ; `parseGarminActivities`, `GarminActivity`).
  - Fichier : `GET /download-service/files/activity/{id}` → zip qui contient le FIT (`garminActivityFile` prend
    la première entrée `.fit`, `.gpx` ou `.tcx` ; un FIT brut est aussi accepté).
  - Erreurs → `GarminException(GarminError)` : `keyRefused`, `tokenRefused`, `network`, `rateLimited` (avec le
    délai de `Retry-After`, en secondes ou en date HTTP), `notFound`, `server`. Ni la clé ni le jeton ne
    paraissent dans un `toString`.
- `GarminSession` (`garmin_session.dart`) : jeton en mémoire seulement, réutilisé tant qu'il lui reste plus
  d'une heure (règle de l'exemple officiel). Jeton refusé (401) : un nouvel échange puis un seul nouvel essai.
  `Retry-After` de 30 s au plus : attente puis un seul nouvel essai ; plus long : arrêt.
- `GarminSync` (`garmin_sync.dart`) : `syncIfDue` (ouverture : clé présente, pas refusée, dernière synchro de
  plus de 15 min), `sync` (tirer pour actualiser ; une seule à la fois), `verify` (une nouvelle clé n'est rangée
  que si Garmin l'accepte), `removeKey`, `setKeyExpiry`, `expiryToWarn` (14 jours avant, une fois par jour),
  `changes`, `lastIssues`.
  - Fenêtre : depuis le curseur (départ de la dernière sortie traitée), ou 30 jours à la première synchro
    (l'historique passe par l'archive Strava), moins un jour de marge. Pages de 20 ; 10 pages et
    50 téléchargements au plus par synchro. Le curseur avance après chaque sortie : une coupure reprend où
    elle s'est arrêtée.
  - Nom Garmin gardé ; sport d'après `activityType.typeKey` (`garminSport`) ; type inconnu → sport du FIT
    (puis marche) : `Sport` n'a pas de valeur « autre ». Doublons : règle de l'import (même sport, départ à
    60 s près).
  - Sans tracé (`hasPolyline` faux : rien n'est téléchargé ; ou FIT sans position) : compté « sans tracé »,
    pas refusé.
  - Échec : rangé dans l'état, avec la prochaine tentative (`Retry-After`, ou 15 min pour un 429 sans
    en-tête) ; aucune exception ne remonte à l'écran.
- `GarminStatusStore` (`garmin_status.dart`) : dans la table `settings` : curseur, dernière synchro et ses
  comptes, dernière erreur (son type seulement) et sa date, prochaine tentative, expiration de la clé et sa
  source (API ou saisie). Rien de secret : la sauvegarde `.sillage` peut l'emporter.
- `KeyVault` (`key_vault.dart`) : `SecureKeyVault` (coffre Android) ; `MemoryKeyVault` pour les tests. La clé
  n'est lue qu'au moment d'un échange.
- Expiration de la clé : l'API ne la donne pas (le jeton vit 24 h). Sillage la déduit seulement si un jeton
  vit moins de 23 h (hypothèse : jeton borné par la fin de la clé, non vérifiée) ; sinon Pierre peut la saisir.

## Enregistrement (`lib/record/`)

- `RecorderService` (un `ChangeNotifier`) : états `idle`, `recording`, `paused` ; `start(sport)`, `pause()`,
  `resume()`, `finish() → Activity?` (null sans point gardé), `discard()` ; `snapshots` (Stream de `LiveSnapshot`),
  `points`, `chrono()`. Reprise : `pending()`, `resumePending()`, `finishPending()`. Le journal n'est supprimé que
  par `discard()` (après l'enregistrement en base, ou pour jeter la sortie) : un arrêt brutal sur l'écran de fin
  ne perd rien.
- Chrono = temps de déplacement d'après les horodatages des points, plus le temps écoulé à l'horloge depuis la
  réception du dernier point (3 s au plus : GPS perdu → chrono arrêté ; rien en pause).
- Autorisations (`PermissionGate`) au moment du Départ : localisation précise (approximative refusée), puis
  notifications (Android 13+). Refus définitif → message et bouton vers les réglages ; notifications refusées →
  l'enregistrement démarre quand même, avec un message.
- `geolocator` en service de premier plan Android (notification « Sillage enregistre »), intervalle 1 s,
  précision maximale, `forceLocationManager: true` (fournisseur `fused` dès Android 12, pas le GPS brut ; voir « Versions et points d'attention »). Le
  service démarre alors que l'application est au premier plan : pas d'autorisation de localisation en
  arrière-plan. Lancer le flux sur l'action « Départ », pas au démarrage de l'application.
- Journal : chaque point est ajouté à `recording.journal` dès sa réception (texte, une ligne par événement :
  en-tête, points bruts, pauses, reprises ; format dans `record/journal.dart`), vidé sur disque toutes les 10
  lignes et à chaque pause. Au lancement, un journal présent propose « Reprendre la sortie interrompue » (le temps
  d'arrêt de l'application devient une pause manuelle : ni distance ni temps inventés) ou « L'enregistrer telle
  quelle ».
- Avant le Départ, un flux d'aperçu sans service de premier plan donne l'état du GPS ; il est fermé avant
  d'ouvrir celui du service (`geolocator` n'en garde qu'un) et rouvert s'il reste muet 8 s.
- Outil d'essai : `tool/rejouer_gpx.sh [-v VITESSE] <fichier.gpx>` envoie les points à l'émulateur
  (`adb -s emulator-5554 emu geo fix`) au rythme de leurs horodatages ; `-v` accélère mais fausse vitesse et
  distance (voir l'aide du script). L'émulateur ne publie une position que si une application écoute le GPS.

## Interface (`lib/ui/`)

Barre du bas : **Activités**, **Enregistrer**, **Progrès** (ordre choisi par Pierre le 18-12). L'appli s'ouvre sur
Activités, ou sur Enregistrer si une sortie est en cours ou interrompue. Réglages : roue dentée en haut de
chaque onglet (`ui/widgets/settings_button.dart`), sauf pendant une sortie et à la fin (rien à régler là).
Coquille (S0) : `ui/app.dart` (thèmes, français), `ui/shell.dart` (onglets en `IndexedStack`), `ui/screens/`
(un écran par onglet, plus Réglages), `ui/widgets/empty_state.dart`. Textes : `lib/ui/l10n/app_fr.arb`, classe
`AppText` (`AppText.of(context)`) ; les fichiers générés `app_text*.dart` ne sont pas versionnés
(`flutter pub get` les refait).
Services (S2) : `ui/services.dart` — `AppServices` (base, dépôts, import, sauvegarde, enregistreur, autorisations,
positions), ouverts dans `main.dart` et donnés aux écrans par `SillageScope.of(context)`. Mise en forme des
mesures : `ui/format.dart` ; libellés et nom proposé par sport (« Course du matin ») : `ui/sport_text.dart`.
Onglet Enregistrer : `ui/record/` (avant, pendant, fin, reprise).
Écrans : enregistrement (avant, pendant, fin), liste, détail, création de segment (choisir début et fin sur le
tracé), segments (liste, détail), records, carte de chaleur, import, réglages.

### Onglet Activités (S3a, `ui/activities/`)

- **Liste** (`activities_screen.dart`, `activity_tile.dart`) : en tête, totaux de la semaine en cours
  (`weeklyTotals(…, weeks: 1)` ; semaine vide = le titre seul ; D+ montré seulement si une sortie de la semaine
  en a un), puis les résumés de `ActivityRepository.list()` (aucun tracé lu), relus à chaque `changes`.
  `ListView.builder` : seules les lignes visibles sont construites. Mesure (critère 6,
  `test/ui/activities_perf_test.dart`, tag `perf`, ordinateur, SQLite par FFI, 1 000 copies de la boucle de 5 km) :
  `list()` 1,8 ms ; première image 237 ms avec 9 lignes construites ; défilement de toute la liste en 149 images,
  moyenne 5,3 ms, médiane 4,8 ms, max 15,8 ms (construction, mise en page, peinture ; sans le rendu GPU).
  Émulateur (APK release arm64, 1 000 sorties importées par l'application, glissements `adb`, images présentées
  relevées par `dumpsys SurfaceFlinger --latency`) : 59 images, 16,7 ms en moyenne (60 Hz), max 18,8 ms, aucune
  au-delà de 20 ms.
- **Détail** (mise en page de la V1 ; l'actuelle : section S13) (`activity_detail_screen.dart`, `activity_detail_data.dart`, `detail_sections.dart`) : carte fixe
  cadrée sur le tracé (`track_map.dart` : `CameraFit.coordinates`, tracé en `track`, départ en `primary`,
  arrivée en `ink`, une source `OsmTiles` par carte), sport et date, quatre chiffres clés (distance, durée de
  déplacement, allure ou vitesse moyenne, D+ GPS ; « – » si inconnu), **records battus** (meilleurs temps de la
  sortie plus rapides que ceux de toutes les sorties du même sport parties avant elle, avec l'ancien temps ou
  « premier temps »), **passages sur segments** (nom, temps, rang parmi tous les passages du segment). Repliés :
  kilomètres (`splits_table.dart` : allure ou vitesse = temps de déplacement / longueur, barre rapportée au
  kilomètre le plus rapide, écart d'altitude GPS), courbes, autres chiffres (temps total, vitesse ou allure max
  sur 30 s, D−, cardio s'il existe, origine). Relu à chaque changement des activités ou des segments.
- **Courbes** (`profile_chart.dart`) : un `CustomPainter` maison plutôt qu'une bibliothèque (une ligne remplie,
  deux graduations, une bande surlignée : aucune dépendance ajoutée). Profil d'altitude = `elevationProfile`
  (axe d'au moins 10 m, pour qu'un profil plat ne ressemble pas à une montagne) ; allure = 1000 / vitesse de
  `speedProfile`, coupée sous le seuil de pause automatique du sport, axe inversé (plus rapide en haut) et borné
  aux 2e et 98e centiles ; vitesse en km/h pour le vélo.
- **Actions** (menu du détail, `activity_actions.dart`) : renommer (nom non vide), supprimer (confirmation, retour
  à la liste), exporter en GPX (`toGpx` écrit de façon synchrone dans le dossier temporaire, fichier
  `sillage-AAAA-MM-JJ-HHMM.gpx`, puis feuille de partage Android par `share_plus`, type `application/gpx+xml`).
- **Création de segment** (`segment_create_screen.dart`, `track_distances.dart`) : deux curseurs (`RangeSlider`) le
  long de la distance du tracé ; chaque position va au point le plus proche (distances cumulées haversine, comme
  la longueur d'un segment) ; la carte surligne la portion, le profil d'altitude (altitudes des points) aussi ;
  début, fin et longueur affichés ; nom obligatoire ; `SegmentRepository.create`, puis message « N passages ».
  Critère 5 (`test/ui/segment_create_test.dart`, curseurs posés aux extrémités de la portion commune de A) :
  A 216,00 s, B 252,89 s, C 288,96 s pour 216 / 252 / 288 théoriques.
- **Lien vers S3b** : `ActivitiesScreen(onOpenSegment: …)` et `ActivityDetailScreen(onOpenSegment: …)` reçoivent
  l'identifiant (texte) du segment touché ; `Shell` ouvre alors `SegmentDetailScreen` (branché en S3b, testé
  dans `test/ui/segments_test.dart`). Clés ARB `activitiesCount` et `activitiesSoon` retirées.
- **Crochet d'essai** (`lib/dev_import.dart`, inactif par défaut) : `--dart-define=SILLAGE_DEV_IMPORT=essai`
  importe au lancement, par `ActivityImporter`, les fichiers poussés par `adb` dans
  `/sdcard/Android/data/com.peetstudio.sillage/files/essai/` (dossier créé par l'application au premier
  lancement : un dossier créé par `adb` ne lui est pas lisible).

### Progrès, segments, chaleur, import, sauvegarde, réglages (S3b)

- **Progrès** (`screens/progress_screen.dart`, `progress/`) : filtre de sport (`sport_filter.dart`, puces « Tous »
  + sports présents, masqué s'il n'y en a qu'un), volume des 12 dernières semaines (`week_chart.dart` :
  `weeklyTotals`, barres en `CustomPainter`, une barre touchée = sa semaine en tête : distance, durée, nombre de
  sorties ; semaine en cours par défaut), puis trois entrées : Records, Segments, Carte de chaleur. Vide : texte
  et bouton « Importer des sorties ». Icône Réglages en haut. Relu à chaque `changes` (`widgets/reload_on_changes.dart`).
- **Records** (`progress/records_screen.dart`) : par sport, chaque distance cible avec le temps, la date et le
  nom de la sortie (`personalBests()`).
- **Segments** (`segments/`) : liste (nom, sport, longueur, passages, meilleur temps) ; détail
  `SegmentDetailScreen(segmentId: String)` (l'identifiant d'un segment est un texte, pas un entier) : petite carte
  du segment (début creux, fin pleine), classement des passages du plus rapide au plus lent (rang, temps, date,
  sortie, allure ou vitesse = longueur du segment / temps), menu renommer et supprimer (confirmation, retour).
- **Carte de chaleur** (`heat/`) : `HeatLayer` dessine les cases au-dessus de la carte OSM, en un
  `CustomPainter` (pas de paquet de carte de chaleur) : une case = une tuile de zoom 18, au moins 1,5 px ;
  6 niveaux sur échelle logarithmique (1 sortie → niveau 0, le maximum → niveau 5), couleur `track` d'opacité
  `SillageOpacity.heatMin` à 1 ; un `Path` par niveau, cases hors écran écartées. Cases mises en tableaux
  (`HeatCells`) une fois par filtre. Zoom de carte jusqu'à 16, cadrage initial sur toutes les cases (zoom 14 au
  plus), sans rotation. Légende : dégradé de 1 au maximum, « sorties par case d'environ N m ».
  Mesure (critère 6, 1 000 activités) : ordinateur (`test/data/heat_perf_test.dart`, tag `perf`, 1 000 sorties
  d'une heure à 1 Hz, 34 Mo de tracés) : grilles en 331 ms, cases prêtes en 370 ms (85 099 cases) ; émulateur
  (APK release arm64, 1 000 sorties restaurées d'une sauvegarde, de 20 à 75 min chacune, de l'ouverture au premier
  dessin) : 299, 329, 298 ms (51 210 cases). Le temps est écrit dans le journal Android si l'application est
  construite avec `--dart-define=SILLAGE_MESURE=true` (ou en version de profil).
- **Import** (`settings/import_screen.dart`, `import_report_view.dart`) : fichiers GPX/TCX/FIT (plusieurs,
  `.gz` ou non, sans filtre d'extension : Android ne connaît pas leurs types) ou archive Strava `.zip` (extraite
  dans le dossier temporaire, supprimée après). Avancement, puis rapport : importées, doublons ignorés, erreurs
  par fichier traduites (`ImportIssueKind` → ARB).
- **Sauvegarde** (`settings/backup_screen.dart`) : « Enregistrer une sauvegarde… » (document créé par Android,
  S5) et « Partager une sauvegarde » écrivent `sillage-AAAA-MM-JJ.sillage` dans le dossier temporaire (les
  anciennes y sont effacées), puis l'enregistrent ou ouvrent la feuille de partage ; « Restaurer » : choix
  du fichier, lecture de sa description, confirmation « Tout remplacer ? » (date et nombre d'activités), puis
  `restore`.
- **Réglages** (`screens/settings_screen.dart`) : pause automatique, sport proposé au départ (`lastSport`,
  l'onglet Enregistrer suit le changement s'il est au repos), entrées Importer et Sauvegarde.
- Accès au système derrière `settings/file_actions.dart` (`FileActions` : choisir, partager, dossier temporaire,
  nettoyage des copies du sélecteur) : doublure `FakeFileActions` dans `test/support/fake_ui.dart`.
- `mapTiles: false` (tests) : cartes sans tuiles, partout.

### Garmin et partage Android (S3c)

- **Réglages > Garmin** (`settings/garmin_screen.dart`, textes et messages dans `garmin_text.dart`) : champ
  masqué (sans correction ni suggestions), « Vérifier » (la clé n'est rangée que si Garmin l'accepte, puis une
  synchro part en arrière-plan), « Retirer » (confirmation), expiration (donnée par l'API, ou saisie par un
  sélecteur de date ; « inconnue » sinon), ligne d'état (dernière synchro et ses comptes, ou dernière erreur et
  sa date, ou prochaine tentative) avec un bouton de synchro, marche à suivre repliée (dépliée sans clé, à
  14 jours de l'expiration ou clé refusée). La même ligne d'état sert de sous-titre à l'entrée Garmin des
  Réglages.
- **Quand** : à l'ouverture et au retour au premier plan (`ui/app_events.dart`, après la première image, sans
  rien bloquer), et en tirant la liste des Activités (`RefreshIndicator`, aussi sur la liste vide). Message
  discret (`SnackBar`) : « N sorties Garmin ajoutées », « rien de nouveau » (seulement sur demande) ou l'erreur
  traduite ; clé refusée → bouton « Voir ». Avertissement d'expiration à l'ouverture, une fois par jour.
- **Partage** : `MainActivity.kt` reçoit `SEND`, `SEND_MULTIPLE` et `VIEW` (« Ouvrir avec »). Chaque
  `content://` est copié sur un fil à part dans `cache/shared/<n>/<nom>` si son nom finit par `.fit`, `.gpx` ou
  `.tcx` (`.gz` compris), sinon il est noté `unsupported` (copie impossible : `unreadable`). Canal
  `sillage/share` : `take` rend et vide la file d'attente, `received` prévient Dart. `launchMode="singleTask"` :
  un partage arrive dans l'instance ouverte (`onNewIntent`), et l'intent de départ n'est lu qu'à la première
  création (pas après une rotation). Filtres d'intention : les types MIME courants (`application/octet-stream`,
  `vnd.ant.fit`, `gpx+xml`, `vnd.garmin.tcx+xml`, XML, gzip…) ; l'extension fait le tri. Côté Dart :
  `ui/share/share_inbox.dart` (`ShareInbox`, doublure `FakeShareInbox`) ; `AppEvents` ouvre
  `ImportScreen(shared: …)` (« Fichier reçu »), qui importe, montre le rapport et supprime les copies.

## Corrections de S5 (relecture et essai de S4)

Ce qui change dans le contrat et les règles ; le détail est dans les commentaires du code.

- **Domaine**
  - `Sport.other` « Autre » : type absent ou inconnu (GPX, CSV, Garmin) ; seuils permissifs (pause
    automatique 0,4 m/s, vitesse plausible 60 m/s) ; pas de records de distance ; filtre « Autre » partout.
  - Nettoyage (`track_filter.dart`) : se recale après un trou de plus de 60 s, ou après 5 points refusés mais
    plausibles entre eux ; le trou compte comme une pause. Un premier point aberrant (ou (0, 0)) est retiré.
  - Pause automatique : un segment rapide isolé dans une suite lente (saut du bruit GPS) prolonge la suite.
    Bruit AR(1) σ 2 m, marche, ρ 0,98 / 0,95 / 0,9 / 0,8 : 255/291/299/300 s comptés avant pour 240 s vrais,
    240/247/259/274 après ; course et vélo inchangés (240 s).
  - Segments : franchissement de la perpendiculaire (voir « Domaine — précisions de S1 »). Le plancher du
    bruit est d'environ √2·σ/v par extrémité : 1 000 tirages des courses B et C, erreur moyenne 0,75 et
    0,88 s, la même qu'avant. Un arrêt près d'une extrémité ne compte plus (photo 270 → 200 s).
  - Inconnu ≠ 0 : vitesse sans points, D+ par kilomètre sans altitude, D+ de la semaine sans altitude (null ;
    `WeekTotal.elevationPartial` si certaines sorties en ont). L'écran montre « – ».
  - Chaleur : un pas qui franchit l'antiméridien n'est pas tracé autour du globe. GPX : nom de
    `metadata/name` en secours, octets NUL de fin tolérés. CSV Strava : en-têtes français acceptés ;
    `stravaRowsWithoutFile` cite les lignes saisies à la main.
- **Données**
  - `DataLock` (`data_lock.dart`), verrou commun réentrant : une synchro Garmin ne démarre pas pendant une
    restauration ou un import (`busy`) ; une restauration attend la synchro.
  - `RestoreSwap` (`restore_swap.dart`) : échange suivi par le marqueur `restore.swap` (`begin`, puis
    `commit`), anciens fichiers mis de côté jusqu'au `commit` ; au lancement, un échange interrompu est
    repris ou annulé, jamais effacé à l'aveugle. Base qui ne s'ouvre plus :
    `main.dart` montre `RescueApp` (« Données illisibles ») qui restaure base fermée
    (`BackupService.restoreClosed`) et garde la base abîmée à part (`sillage.db.illisible-<date>`).
  - Migration 2 : colonne `activities.auto_pause` (réglage de l'enregistrement, gardé dans les
    statistiques rangées). Identifiant d'une sortie enregistrée = heure de départ (`recordingId`) : un
    second « Enregistrer » après un arrêt ne crée pas de doublon.
  - Garmin : recouvrement de 7 jours avant le curseur, identifiants déjà traités retenus
    (`garmin_seen`), doublons écartés ; source `garmin` ; synchro arrêtée au retrait de la clé ; toute
    autre erreur rangée en `GarminError.local`.
  - Plafonds : fichier importé ou partagé de plus de 64 Mo refusé sans être lu (`maxImportBytes`, aussi
    côté Kotlin) ; entrée de zip décompressée en flux, refusée au-delà de sa taille annoncée
    (`zip_entry.dart` : 64 Mo pour une activité, 1 Gio pour une entrée de sauvegarde).
  - Sauvegarde Android : remplacée par la décision 004 (voir « Restes de S5 (S5b) »).
- **Interface**
  - « Enregistrer dans un fichier » à côté du partage, pour la sauvegarde et le GPX : `FileActions.saveAs`
    (`file_picker` `saveFile` : Android crée le document). Le partage n'est plus attendu (un partage vers
    Sillage lui-même ne finit jamais) : l'état « en cours » se relâche toujours.
  - Carte de chaleur : vue initiale sur le groupe de cases voisines qui a le plus de passages ; légende
    sous la carte, « 1 sortie par case » quand le maximum vaut 1.
  - Courbe d'allure : moyenne glissante centrée sur environ 60 s de distance (30 s avant S13), annoncée sous le titre ; axes
    alignés (même marge à gauche).
  - Records : « temps écoulé, arrêts compris » annoncé. Nombres groupés (« 1 000 ») : les nombres entiers
    des textes ARB passent par `decimalPattern`.

## Restes de S5 (S5b)

- **Sauvegarde Android (décision 004)** : rien dans le nuage ; transfert d'appareil à appareil seulement pour
  la base (`app_flutter/sillage.db`, `-wal`, `-journal`) et `app_flutter/tracks/` ; le coffre, le journal
  d'enregistrement et les préférences jamais. Trois fichiers : `xml/data_extraction_rules.xml` (Android 12+),
  `xml-v28/backup_rules.xml` (API 28 à 30, `requireFlags="deviceToDeviceTransfer"`), `xml/backup_rules.xml`
  (API 24 à 27 : tout exclu, le drapeau n'existant pas). L'écran Sauvegarde le dit en une ligne. Test :
  `test/data/android_backup_rules_test.dart`.
- **Vitesse et allure max** : meilleure moyenne sur `maxSpeedWindowSeconds` = 30 s de temps actif (la
  vitesse en direct garde 10 s) ; une sortie plus courte que la fenêtre prend sa moyenne. Même fenêtre que le
  lissage des courbes, annoncée dans le libellé. Les sorties déjà en base gardent l'ancienne valeur jusqu'à
  leur prochain enregistrement (pas de migration : application non publiée).
- **Codes d'erreur** : `FileError` (`domain/file_error.dart`), `BackupError` (`data/backup_info.dart`),
  `NewerDataException` (`data/migrations.dart`). L'interface les traduit par `ui/error_text.dart`
  (`errorText`) ; aucun texte d'erreur venu du code n'est affiché (au pire « erreur inattendue »).
- **Sauvegarde sans certains tracés** : `BackupInfo.tracks` et `missingTracks` (compte des entrées de tracé du
  zip) ; la confirmation de restauration l'annonce ; ces sorties s'ouvrent sur « Tracé illisible ».
- **Totaux de la semaine** : mixin `DayWatch` (`ui/widgets/day_watch.dart`) : relu au retour au premier plan
  et à minuit ; horloge injectable (`clock`) dans Activités et Progrès.
- **Actions lancées sans attendre** : `runGuarded` / `guarded` (`ui/widgets/guarded.dart`) : l'erreur est
  attrapée et dite (« Action impossible : … ») ; réglages, renommer, supprimer, sport, Garmin, actualiser.
- **Application fermée depuis les récentes pendant un enregistrement** (émulateur, API 36) : Android tue le
  processus et le service (« remove task ») ; à la réouverture, la reprise par le journal propose la sortie
  (« Sortie interrompue », distance d'avant l'arrêt), et la reprendre continue l'enregistrement ; le trou
  compte comme une pause.

## Identité

- Police Space Grotesk (la même que Mollo), chiffres tabulaires pour le chrono et les mesures.
- Fond blanc cassé `#F7F8F6`, encre `#13212A`, couleur principale vert d'eau profond `#0E7C74`, tracé magenta
  `#C2185B` (lisible sur la carte OSM), alerte `#B3261E`. Thème sombre : même idée de nuit.
- Gros chiffres pendant l'enregistrement ; ailleurs, peu de blocs ; statistiques en liste, sans repli.
- En code : `lib/ui/tokens.dart` — `SillageColors` (palettes claire et sombre, extension du thème :
  `SillageColors.of(context)`), `SillageSizes`, `figureStyle` (chiffres tabulaires), `sillageTheme(brightness)`.
  Thème sombre : fond `#0E1519`, encre `#E3EAE7`, principale `#4FB8AD`, tracé `#F06292`, alerte `#F2B8B5`.
- Icône (S3b) : un sillage (trace en S) blanc cassé terminé par une tête magenta, sur le vert d'eau. Icône
  adaptative Android 8+ (`res/mipmap-anydpi-v26/ic_launcher.xml` : fond `@color/ic_launcher_background`,
  premier plan et version d'une couleur en vecteurs dans `res/drawable/`) ; PNG pour Android 7 rendus depuis
  `tool/icone/sillage.svg` par `sh tool/icone/rendre.sh` (`rsvg-convert`). Les couleurs XML sont recopiées de
  `tokens.dart` (Android ne peut pas les lire).
- Petite icône de la notification d'enregistrement : `res/drawable/ic_notification.xml` (le sillage, blanc sur
  transparent), donnée à `geolocator` par son nom (`AndroidResource`) ; `res/raw/keep.xml` la garde dans la
  version de publication.

## Tests et outils

- `test/domain/` : valeurs de référence ; fichiers d'exemple dans `test/fixtures/` (écrits à la main ou générés
  par `tool/`). Un FIT et un TCX réalistes, générés par un script de l'outil, pas copiés d'un tiers.
- `tool/parcours.dart` (`dart run tool/parcours.dart`) : génère des sorties GPX synthétiques déterministes
  autour du bois de Vincennes (boucle de course de 5 km, aller-retour à vélo de 20 km, trois courses sur une même
  portion de 800 m à 4:30, 5:15 et 6:00/km, parcours de 1 km pour l'émulateur), avec bruit GPS corrélé et
  altitude. Distances de référence, temps sur la portion et méthode : `test/fixtures/README.md` (écrit par
  l'outil). Le même outil écrit aussi (S1) les FIT (`tool/parcours/fit_writer.dart`, écrivain minimal conforme
  au protocole), le TCX et un faux extrait d'archive Strava (`test/fixtures/archive_strava/`), tirés des mêmes
  points ; tout est décrit dans le README des fixtures.
- Mesures de vitesse : `test/domain/perf_test.dart`, tag `perf` (déclaré dans `dart_test.yaml`). Les tests sont
  rapides et donc inclus par défaut ; `flutter test --exclude-tags perf` les écarte.
- Émulateur : toujours `adb -s emulator-5554`.
- Garmin (S3c) : `test/support/fake_garmin.dart` (faux serveur Garmin sur `MockClient` : échange, pages,
  zips, réponses imposées, journal des requêtes). Aucune vraie clé dans le dépôt.

## Statistiques détaillées (S6, décision 005)

- **Domaine** : `TrackPoint.cadence` (pas/min des deux pieds, tr/min à vélo) et `.power` ; `WatchData`
  (`watch.dart`), lu par `src/fit_watch.dart` (messages 18 et 216) ; `computeInsights` (`insights.dart`, calculs
  dans `src/insights_compute.dart`) : vitesse par point sur 30 s centrées, échelle de couleur, courbes, cardio par
  kilomètre, allure à plat, moitiés, dérive ; `speedBands` ; `overviewOf` (bilan) ; `compareToSimilar`,
  `weeklyLoads` (`trends.dart`) ; `weeklyTotals` et `monthlyTotals` rendent des `PeriodTotal`.
- **Données** : tracé `.trk` version 2 (cadence, puissance ; la version 1 se lit toujours) ; schéma 3 : colonnes
  `watch` (JSON ; null = fichier jamais relu), `avg_hr`, `avg_cadence`. `trends()` et `bestEffortRanks` ne
  chargent aucun tracé. `bestEfforts` et `elevationProfile` doivent rester voisins dans le JSON des statistiques.
- **Garmin** : `completeGarminOutings` relit les sorties dont `watch` est null ; rapprochement par
  `matchingActivity` (la sortie part pendant l'activité : la montre démarre parfois bien avant le signal GPS).
  La VO2 max vient du résumé (`vO2MaxValue`), le FIT ne l'a pas.
- **Écrans** : `activities/speed_track.dart` (tracé coloré, légende), `folded_sections.dart` (ordre des blocs),
  `insight_sections.dart`, `charts_block.dart` ; `progress/volume_chart.dart`, `overview_screen.dart`,
  `trends_screen.dart`. Thème dans `ui/theme.dart`, couleurs toujours dans `tokens.dart`.

## Distance de la montre et historique Garmin (S7, décision 006)

- **Domaine** : `TrackPoint.odometer` (m depuis le départ, à tous les points ou à aucun ; trié dans
  `formats/fit.dart`), `WatchData.leadSeconds`, `WatchData.reader`. `TrackAccumulator` prend la distance de la montre
  si elle est là ; ses cumuls commencent alors à ce qui précède le signal GPS, et `stats_compute` les ramène à
  (0 m, 0 s) pour les kilomètres et les meilleurs temps.
- **Données** : tracé `.trk` version 3 (bit 5 ; 2,5 octets de plus par point). Monter `watchReaderVersion` fait
  relire toutes les sorties Garmin à la synchro (50 au plus à la fois).
- **Garmin** : `garmin_history.dart` ; un verrou par sortie (un enregistrement peut finir pendant l'import), synchro
  `busy` pendant ce temps. `hasTrack` vient de `startLatitude` : l'API personnelle ne donne pas `hasPolyline`.
- **Dénivelé (S8, décision 007)** : `SummaryFigures` (VO2 max, D+, D−) vient du résumé Garmin, jamais du fichier ;
  `completeGarminOutings` n'appelle `addSummary` (sans téléchargement) que si le fichier a déjà tout donné.

## S10 : circuits (décision 008)

- `domain/circuits.dart` : `CircuitKind` (sport, distances), `Circuit` (JSON), `repeatedShare` (part repassée à moins de
  20 m, pas de 15 m) ; `circuitToGpx` dans `formats/gpx.dart`.
- `data/circuits/` : `BrouterApi` (un appel, erreurs `CircuitError`), `CircuitFinder.propose` (flux de boucles ; le
  rapport longueur / éloignement se corrige d'une réponse à l'autre), `FollowedCircuit` (circuit suivi, gardé dans les
  réglages sous `circuit` ; oublié quand le journal de la sortie disparaît).
- `ui/circuits/` : `CircuitSlot` (écran Enregistrer), `CircuitScreen`, `CircuitMap`. `LiveMap.circuit` : dessin
  pendant la sortie.

## S11 : statistiques en liste

`ui/activities/stat_sections.dart` : un titre puis ses lignes, pour chaque bloc ; plus rien à déplier.

## S12 : circuit envoyé à la montre (décision 009)

- `FileActions.openInGarminConnect` → canal `sillage/share`, méthode `openInGarminConnect` → `GarminConnect.kt`
  (`ACTION_VIEW` ciblé sur Garmin Connect ; faux s'il est absent).
- `CircuitFileProvider` (autorité `<application>.circuits`) : ne donne que `cache/export`, en lecture, au destinataire.

## S13 : nouveau design (décision 010)

- **Socle** : `ui/sizes.dart` (tailles, opacités) ; `SillageColors.night` (panneau sombre de l'enregistrement, dans les
  deux thèmes) ; `mapFilter` (fond OSM adouci par un `ColorFilter`, tuiles inchangées) ; `OsmLayer` et `OsmCredit`
  (`ui/map_tiles.dart`), communs à toutes les cartes. Le fond de carte est clair dans les deux thèmes : tracés, points
  et boutons sombres posés dessus prennent les couleurs du thème clair.
- **Carte et panneau** : `widgets/map_sheet.dart` (`MapSheet`) pour Enregistrer, Pendant et Circuits. La carte prend
  la place que laisse le panneau ; s'il n'en reste pas `sheetMapMin`, l'écran défile, ouvert calé sur les boutons
  (petit écran, grands caractères, paysage). Boutons et pastilles sur la carte : `widgets/map_button.dart`.
- **Formes des tracés** : `domain/shape.dart` (`shapeOf` : 64 points au plus, en mètres ; `busiestArea` : secteur le
  plus fréquenté) et `data/track_shapes.dart` (`TrackShapes`, en mémoire, lus une fois dans un isolat, oubliés après
  une restauration). Servent aux pastilles de la liste et à l'aperçu de la carte de chaleur. Rien de nouveau en base.
- **Activités** : `LatestCard` (dernière sortie, tracé coloré sur la carte), puis une ligne par sortie, par mois.
- **Pendant une sortie**, la barre d'onglets disparaît de l'onglet Enregistrer (`ui/shell.dart`).
- **Progrès** : `progress/bars_painter.dart` (`BarNotes` : moyenne des 12 périodes, vides comprises, valeur la plus
  haute et valeur choisie, dates) et `progress/progress_menu.dart` (chaque entrée montre son chiffre). Bilan, Tendances
  et Records y parlent d'un seul sport : celui du filtre, sinon le plus pratiqué, dont l'icône s'affiche. Record mis
  en avant : la distance atteinte la plus proche de 5 km, 20 km à vélo.
- **Détail** : `detail_page.dart` (la carte se replie en barre de titre), `best_times.dart` (meilleurs temps et records
  réunis), `splits_table.dart` (`splitGaps` : écart à l'allure moyenne, demi-barre entière = plus grand écart de la
  sortie, au moins 10 s/km ou 1 km/h), `track_curve.dart` (courbes sur un axe de distance commun).
- Bornes des courbes (`axisBounds`) : minimum et maximum réels ; 2e et 98e centiles seulement quand des valeurs
  aberrantes étendraient l'axe de plus de 1,6 fois.
- Tests des écrans : vraie police de l'application (`test/ui/flutter_test_config.dart`), pour que les débordements
  soient ceux du téléphone.
