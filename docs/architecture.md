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

| Paquet | Version (S0) | Raison |
| --- | --- | --- |
| `geolocator` | 14.1.2 (Android 5.2.1) | Position GPS, flux en service de premier plan Android (écran éteint). |
| `flutter_map`, `latlong2` | 8.4.0, 0.10.1 | Carte OSM, tracé, couches dessinées (chaleur, segments). |
| `sqflite`, `path_provider` | 2.4.2+1, 2.1.6 | Base locale et dossier des tracés. |
| `file_picker`, `share_plus` | 13.6.0, 13.3.1 | Import de fichiers et du dossier d'archive ; export GPX et sauvegarde. |
| `permission_handler` | 12.0.3 (Android 13.0.1) | Autorisation des notifications (Android 13+) pour le service de premier plan. |
| `intl`, `flutter_localizations` | 0.20.2, SDK | Dates, nombres, textes français. |
| `archive` | 4.7.1 (déjà là en dépendance indirecte) | Fichier de sauvegarde `.sillage` (zip, écrit et lu en flux depuis le disque). `dart:io` sait compresser (`GZipCodec`) mais pas lire ni écrire un zip ; le format zip garde la sauvegarde ouvrable à la main. |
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
    disabled » ; avec `AndroidSettings(forceLocationManager: true)` (GPS brut d'Android) les positions arrivent.
    Recommandé pour Sillage : un tracé sportif veut le GPS brut, sans fusion Wi-Fi ;
  - Android 14+ : `Position.altitude` est l'altitude au-dessus du niveau de la mer (le paquet la préfère quand
    elle existe). Sur l'émulateur, l'altitude envoyée par `geo fix` est ellipsoïdale : l'application lit environ
    44 m de moins à Paris ; le dénivelé n'en est pas changé.
- **`flutter_map` 8.4** : cache des tuiles **intégré et actif par défaut** (`BuiltInMapCachingProvider`, pour
  `NetworkTileProvider`) : fichiers dans le dossier de cache de la plateforme (que le système peut vider),
  1 Go au plus par défaut, fraîcheur selon les en-têtes HTTP. Aucune dépendance de cache à ajouter. Passer
  `userAgentPackageName: 'com.peetstudio.sillage'` à `TileLayer` (en-tête demandé par OSM). Attribution : les
  nouveaux `SimpleAttributionLayer` / `ExpandableAttributionLayer` (les anciens widgets sont dépréciés, donc
  refusés par `--fatal-infos`). Un `PlaceholderGridLayer` sert de fond par défaut sans réseau.
- **Taille** : l'APK de débogage pèse environ 150 Mo (noyau Dart de débogage) ; l'APK de publication arm64,
  16 Mo.

## Domaine (`lib/domain/`) — contrat

Le contrat est **en code** depuis S0 : `lib/domain/` (signatures exactes, corps `throw UnimplementedError()`,
règles en `///`), tout exporté par `lib/domain/domain.dart`. En cas d'écart, le code fait foi ; toute précision se
reporte ici. Fichiers : `sport.dart`, `models.dart`, `geo.dart`, `stats.dart`, `live.dart`, `segments.dart`,
`records.dart`, `totals.dart`, `heat.dart`, `formats/` (gpx, tcx, fit, strava_archive, activity_file) ;
`equality.dart` et `json.dart` sont internes (non exportés). La doc `///` est obligatoire dans `lib/domain/`
(`public_member_api_docs`, via `lib/domain/analysis_options.yaml`).

```dart
enum Sport { run, ride, walk, hike }   // + autoPauseSpeed (m/s) et maxPlausibleSpeed (m/s) par sport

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
  final double avgSpeed, maxSpeed;  // m/s ; avg = distance / moving ; max lissée sur 10 s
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
Activity parseGpx(String xml); Activity parseTcx(String xml); Activity parseFit(Uint8List bytes);
String toGpx(Activity a);    // relu par parseGpx : mêmes points, nom et sport
// .gpx, .tcx, .fit, éventuellement .gz (GZipCodec) ; extension sans casse ; inconnue → FormatException.
Activity parseActivityFile(String fileName, Uint8List bytes);
// Archive Strava : activities.csv → nom, sport, fichier, date pour chaque activité qui a un fichier.
class StravaArchiveEntry { final String name; final Sport sport; final String path; final DateTime date; }
List<StravaArchiveEntry> parseStravaActivitiesCsv(String csv);
Sport sportFromStravaType(String type);   // Run, Ride, Walk, Hike, VirtualRide… (et libellés français) ;
                                          // inconnu → walk
```

`ActivitySummary` = id, sport, name, start, distance, moving, elevationGain, avgSpeed (ce que la liste affiche).
Les lecteurs lèvent `FormatException` avec un message clair ; un fichier sans point GPS est refusé.
JSON : dates en ISO 8601 UTC, sport par son nom, paires en `[a, b]`, clés de `bestEfforts` en texte.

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
  lecteur) ; l'écran traduit le type d'erreur par les ARB. Nom vide : l'appelant fournit `defaultName`.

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
  précision maximale, `forceLocationManager: true` (GPS brut ; voir « Versions et points d'attention »). Le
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

Barre du bas : **Enregistrer**, **Activités**, **Progrès**. Réglages depuis Progrès (icône en haut).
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

## Identité

- Police Space Grotesk (la même que Mollo), chiffres tabulaires pour le chrono et les mesures.
- Fond blanc cassé `#F7F8F6`, encre `#13212A`, couleur principale vert d'eau profond `#0E7C74`, tracé magenta
  `#C2185B` (lisible sur la carte OSM), alerte `#B3261E`. Thème sombre : même idée de nuit.
- Gros chiffres pendant l'enregistrement ; ailleurs, peu de blocs, détail replié.
- En code : `lib/ui/tokens.dart` — `SillageColors` (palettes claire et sombre, extension du thème :
  `SillageColors.of(context)`), `SillageSizes`, `figureStyle` (chiffres tabulaires), `sillageTheme(brightness)`.
  Thème sombre : fond `#0E1519`, encre `#E3EAE7`, principale `#4FB8AD`, tracé `#F06292`, alerte `#F2B8B5`.

## Tests et outils

- `test/domain/` : valeurs de référence ; fichiers d'exemple dans `test/fixtures/` (écrits à la main ou générés
  par `tool/`). Un FIT et un TCX réalistes, générés par un script de l'outil, pas copiés d'un tiers.
- `tool/parcours.dart` (`dart run tool/parcours.dart`) : génère des sorties GPX synthétiques déterministes
  autour du bois de Vincennes (boucle de course de 5 km, aller-retour à vélo de 20 km, trois courses sur une même
  portion de 800 m à 4:30, 5:15 et 6:00/km, parcours de 1 km pour l'émulateur), avec bruit GPS corrélé et
  altitude. Distances de référence, temps sur la portion et méthode : `test/fixtures/README.md` (écrit par
  l'outil). Pas encore de FIT ni de TCX : à S1.
- Émulateur : toujours `adb -s emulator-5554`.
