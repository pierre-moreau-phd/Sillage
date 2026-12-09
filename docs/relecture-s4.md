# Sillage — relecture indépendante S4

Dépôt `/Users/pierre/Projets/perso/Sillage`, branche `main`, commit `3d6ff5f`. Lecture seule : aucun fichier du
dépôt modifié (`git status` propre après les essais).

**Méthode.** Le relecteur principal a couvert les données, l'enregistrement, Garmin, la sécurité et Android.
Deux relecteurs en parallèle ont couvert le domaine (`lib/domain/`), puis l'interface et les règles du projet.
Leurs constats clés ont été recontrôlés en relançant leurs essais : `domaine/s1`, `s3`, `s7` et les quatre
sondes de `ui/`.

**Base de départ.** `dart analyze --fatal-infos` ne signale rien. `dart format` ne change aucun fichier.
`flutter test --exclude-tags perf` passe 232 tests sur 232.

**Essais.** Tous les chemins ci-dessous partent de
`/private/tmp/claude-502/-Users-pierre-Projets/1a0db6d7-a176-437f-aa33-ef13c3627b5d/scratchpad/s4-relecture/`.
- `essais/` : scripts du relecteur principal. On lance les `.dart` avec
  `dart --packages=/Users/pierre/Projets/perso/Sillage/.dart_tool/package_config.json`, et les `_test.dart`
  avec `flutter test <chemin>` depuis le dépôt.
- `domaine/` : scripts sur le domaine.
- `ui/` : sondes de l'interface.

**Gravité.**
- **Grave** : perte de données, fuite, plantage ou chiffre faux affiché.
- **Moyen** et **mineur** : le reste, par ordre d'importance.
- **« À confirmer »** : hypothèse non reproduite.

## Bilan

| Gravité | Nombre |
| --- | --- |
| Grave | 4 |
| Moyen | 13 |
| Mineur | 30 |

Les constats graves :
1. **Restauration pendant une synchro Garmin.** Le curseur de la synchro est écrit dans la base restaurée, et
   des sorties Garmin sont perdues pour de bon.
2. **Curseur Garmin.** Une sortie arrivée sur Garmin après une sortie plus récente n'est jamais importée.
3. **Nettoyage sans recalage et sport « marche » par défaut.** Un vélo sans type, un ski venu de Strava, un
   premier point en (0, 0) ou un trou en voiture réduisent le tracé à 1 point. L'activité est rangée à
   « 0 km, Marche ».
4. **Temps de segment gonflé par un arrêt près du départ ou de l'arrivée.** Exemple : 270 s au lieu de 200
   pour une photo au sommet.

---

## 1. Perte ou corruption de données

### 1.1 — grave — Une restauration pendant une synchro Garmin mélange les deux bases
- **Où** :
  - `lib/data/backup.dart:119-148` ;
  - `lib/data/store.dart:66-74` ;
  - `lib/ui/app_events.dart:53-55` ;
  - `lib/data/garmin/garmin_sync.dart:182-199`.
- **Scénario** :
  - Pierre va dans Réglages > Sauvegarde > Restaurer.
  - Au retour du sélecteur de fichiers, l'application repasse au premier plan. `AppEvents` lance alors
    `syncIfDue` si la dernière synchro date de plus de 15 min.
  - Pendant les téléchargements, Pierre confirme « Tout remplacer ». `replaceFiles` ferme la base sous la
    synchro, qui continue dans la base restaurée : elle y range ses sorties suivantes **et avance son
    curseur**.
  - Les sorties importées avant l'échange étaient dans l'ancienne base : elles disparaissent. Le curseur
    restauré les dit pourtant traitées, donc elles ne reviendront jamais.
  - Variante : un tracé écrit juste avant le renommage part dans `tracks.old`, qui est effacé. Sa ligne,
    insérée après la réouverture de la base, désigne alors une activité sans tracé.
- **Vérifié par essai** (`essais/garmin_race_test.dart`, test « restauration pendant une synchro ») :
  - au départ, une sauvegarde A vide, puis une synchro de 3 sorties retenue au 2e téléchargement ;
  - on restaure A pendant ce temps ;
  - à la fin, la base contient 1 activité et un curseur à 09:00. La course de 07:00 est perdue pour de bon.
  - Sans cet entrelacement, le curseur restauré serait vide et la synchro suivante reprendrait la course.
- **Correction** : un verrou commun à la restauration, à l'import, à la synchro et à l'enregistrement en base.
  La restauration attend la fin de la synchro en cours et en interdit une nouvelle tant qu'elle n'est pas
  finie.

### 1.2 — grave — Une sortie arrivée en retard sur Garmin n'est jamais importée
- **Où** : `lib/data/garmin/garmin_sync.dart:178-181` (filtre `départ > curseur`) et `:198`.
- **Scénario** :
  - Le vélo du soir, enregistré sur un compteur Edge, est synchronisé à 19:00 : le curseur passe à 18:00.
  - La course du matin (07:00), faite avec la montre, n'arrive sur Garmin Connect qu'à 21:00.
  - La synchro suivante la voit bien dans la liste (marge d'un jour), puis l'écarte : son départ est avant le
    curseur.
- **Vérifié par essai** (`essais/garmin_race_test.dart`, 1er test) : la 2e synchro donne « ajoutées 0,
  ignorées 0 ». Seul « Vélo du soir » est en base.
- **Correction** : garder toutes les sorties parties après `curseur − 1 jour`, ou retenir les identifiants
  Garmin déjà traités. La règle des doublons écarte ensuite celles déjà rangées.

### 1.3 — moyen — L'échange de fichiers de la restauration n'est pas « tout ou rien »
- **Où** : `lib/data/backup.dart:131-142`, `lib/data/store.dart:66-74`.
- **Scénario** :
  - L'application s'arrête entre deux des trois renommages : `tracks → tracks.old`, puis
    `restore.tmp/tracks → tracks`, puis la base. Au relancement, on a l'ancienne base avec les nouveaux tracés,
    ou un dossier `tracks/` recréé vide.
  - Rien ne termine ni n'annule l'échange au démarrage.
  - La restauration suivante **efface `tracks.old`** (l. 131-132), qui est la seule copie des anciens tracés.
  - Si `swap` lève une exception, `finally` rouvre l'ancienne base sans remettre les anciens tracés en place.
- **Vérifié** dans le code. La fenêtre est courte et l'arrêt brutal n'a pas été reproduit.
- **Correction** : mettre base et tracés dans un même dossier, échangé par un seul renommage. À défaut, écrire
  un marqueur d'échange et le terminer ou l'annuler au lancement. En cas d'erreur, remettre `tracks.old` en
  place.

### 1.4 — moyen — Un journal abîmé bloque l'onglet Enregistrer, et la sortie n'est pas reprise
- **Où** :
  - `lib/record/journal.dart:183` (`readAsLinesSync` en UTF-8 strict) ;
  - `lib/record/recorder_service.dart:95` ;
  - `lib/ui/record/record_screen.dart:96-108` (`_init` lancé sans `await` ni `try`).
- **Scénario** :
  - Des octets invalides se trouvent en fin de journal, par exemple un bloc non écrit au moment d'une coupure.
  - `RecordingJournal.read` lève `FileSystemException` au lieu d'ignorer la ligne. `pending()` propage
    l'erreur et `_init` s'arrête.
  - `_loading` reste vrai : l'onglet tourne sans fin à chaque lancement. On ne peut ni enregistrer ni
    reprendre.
- **Vérifié par essai** (`essais/journal_utf8.dart`) : « read lève FileSystemException: Failed to decode data
  using encoding 'utf-8' ». Le déclencheur reste rare.
- **Correction** :
  - lire les octets et décoder avec `allowMalformed: true`, pour ignorer une ligne illisible comme une ligne
    coupée ;
  - mettre un `try` dans `_init`, qui affiche l'écran Avant en cas d'erreur.

### 1.5 — moyen — Un retour arrière pendant un import arrête l'import sans rien dire
- **Où** :
  - `lib/ui/settings/import_screen.dart:49` : `_defaultName` lit `AppText.of(context)` au moment de l'appel ;
  - même motif dans `lib/ui/settings/garmin_screen.dart:56,68`.
- **Scénario** :
  - Pierre importe des fichiers sans nom, puis fait retour pendant l'import.
  - Le contexte est détruit et `AppText.of` lève une erreur, y compris en version de publication.
  - `_finish` arrête tout le lot. Les sorties déjà rangées avec `notify: false` ne déclenchent aucun
    `changes`.
- **Vérifié par essai** (`ui/ui_probe_test.dart`, B) :
  - avec retour : 0 importés sur 2, aucun événement `changes`, aucun message ;
  - témoin sans retour : 2 sur 2.
- **Cas Garmin** : la synchro lancée après « Vérifier » continue hors de l'écran. Elle ne bute que sur une
  sortie Garmin sans nom (à confirmer).
- **Correction** : prendre `final t = AppText.of(context)` avant le premier `await`, comme le font déjà
  `activities_screen.dart:82` et `app_events.dart:69`.

### 1.6 — mineur — Un arrêt juste après « Enregistrer » crée un doublon
- **Où** :
  - `lib/ui/record/record_screen.dart:245-246` ;
  - `lib/data/activity_repository.dart:98-102` ;
  - `lib/record/recorder_service.dart:139-147`.
- **Scénario** :
  - `save` a rangé la sortie, puis l'application est tuée avant `discard()`.
  - Au relancement, le journal propose de reprendre la sortie. « L'enregistrer telle quelle » la range une
    2e fois, sous un nouvel identifiant (`newId()`), car `save` ne cherche pas de doublon.
  - La fenêtre est courte.
- **Correction** : écrire l'identifiant rangé dans le journal (ligne `f <id>`), ou appliquer `hasDuplicate`
  à la reprise.

### 1.7 — mineur — La copie de la base de sauvegarde se fait hors du point de contrôle WAL (à confirmer)
- **Où** : `lib/data/backup.dart:84-99`.
- **Scénario** :
  - Cela suppose qu'Android ouvre la base en WAL, ce que fait le mode de compatibilité d'Android 9+ (à
    vérifier sur l'appareil).
  - Une écriture, une synchro Garmin par exemple, peut arriver entre `wal_checkpoint` et la transaction.
    Elle reste alors dans `-wal`.
  - La copie du seul `sillage.db` la perd, alors que `sillage.json` la compte.
- **Correction** : `VACUUM INTO` vers `backup.db.tmp`, qui donne une copie cohérente faite par SQLite.

### 1.8 — mineur — La sauvegarde et la restauration ne vérifient pas les tracés
- **Où** :
  - `lib/data/backup.dart:165-168` : un tracé absent est sauté sans le dire ;
  - `:124-130` : le contrôle se limite à `COUNT(*)`.
- **Scénario** : un tracé manque au moment de la sauvegarde. Après restauration, l'activité ne s'ouvre plus
  (voir 5.4), et rien ne l'annonce.
- **Correction** : compter les tracés écrits et extraits, et refuser ou annoncer tout écart avec le nombre
  d'activités.

### 1.9 — mineur — Fermer Sillage depuis les applications récentes arrête l'enregistrement (à confirmer sur l'émulateur)
- **Où** : `geolocator_android` 5.2.1, `GeolocatorPlugin.onDetachedFromEngine` → `unbindService`. Le service de
  premier plan est seulement lié : il meurt avec le moteur Flutter de l'activité.
- **Scénario** :
  - Pierre balaie Sillage des applications récentes pendant une sortie : l'enregistrement s'arrête.
  - Le journal permet la reprise (le trou devient une pause), mais la sortie est amputée.
  - Le critère 2 ne couvre que « écran éteint, application en arrière-plan ».
- **Correction** : vérifier sur l'émulateur. Si c'est confirmé, l'écrire comme limite connue, ou démarrer le
  service avec `startForegroundService`.

## 2. Sécurité et vie privée

### 2.1 — moyen — Fichier partagé : aucune limite de taille
- **Où** :
  - `android/app/src/main/kotlin/com/peetstudio/sillage/MainActivity.kt:99-101` ;
  - `lib/data/importer.dart:189`.
- **Scénario** :
  - `MainActivity` est exportée : n'importe quelle application peut lui envoyer `ACTION_SEND` vers un
    `content://` nommé `x.gpx`, avec un flux énorme ou sans fin.
  - `copyTo` remplit alors le stockage du téléphone.
  - Si le flux finit, `readAsBytesSync` lit tout d'un bloc dans l'isolat. La mémoire manque et l'application
    est tuée.
  - Le nom et le type sont bien contrôlés, pas la taille.
- **Vérifié** dans le code.
- **Correction** : arrêter la copie au-delà d'un plafond (par exemple 64 Mo) et la signaler comme « fichier
  trop gros ».

### 2.2 — mineur — La sauvegarde Android envoie base, tracés et journal dans le nuage
- **Où** :
  - `android/app/src/main/AndroidManifest.xml:20-25` ;
  - `res/xml/backup_rules.xml` ;
  - `res/xml/data_extraction_rules.xml`.
- **Constat** :
  - Seul le coffre est exclu, et `allowBackup` vaut vrai par défaut.
  - `app_flutter/` part donc dans la sauvegarde Google : `sillage.db`, les tracés GPS (domicile compris) et
    `recording.journal`.
  - Il revient sur un nouveau téléphone, journal compris : Sillage y proposerait alors de reprendre une
    ancienne sortie interrompue.
  - Cela contredit « 100 % locale » sans décision écrite.
- **Correction** : trancher dans une décision. Si la réponse est « local », exclure aussi le domaine `file`, ou
  au moins `recording.journal`.

### 2.3 — mineur — Aucun plafond de décompression pour les archives et les sauvegardes
- **Où** :
  - `lib/data/strava_zip.dart:78` ;
  - `lib/data/backup.dart:218` ;
  - `lib/data/garmin/garmin_activity.dart:117`.
- **Scénario** : un zip de quelques Mo dont une entrée se décompresse en plusieurs Go. `readBytes()` la met
  entière en mémoire et l'application est tuée. Le fichier est choisi par l'utilisateur.
- **Correction** : refuser les entrées trop grosses (taille annoncée) et écrire en flux vers le disque.

## 3. Justesse des calculs

### 3.1 — grave — Le nettoyage ne se recale jamais : un tracé peut tomber à 1 point, importé sans erreur
- **Où** :
  - `lib/domain/src/track_filter.dart:40-47` : un saut se mesure toujours depuis le dernier point gardé ;
  - `lib/domain/src/import_guard.dart:32` : un seul point suffit pour accepter l'activité ;
  - sport « marche » par défaut : `lib/domain/formats/gpx.dart:45`, `tcx.dart:42-48`, `fit.dart:66`,
    `strava_archive.dart:100` ;
  - ce sport est appliqué avant le nettoyage par `lib/data/importer.dart:190` et
    `lib/data/garmin/garmin_sync.dart:236-242`.
- **Déclencheurs vérifiés** :
  - **Sport absent → marche, plafond 5 m/s.**
    - GPX de vélo sans `<type>`, cas courant des exports Komoot, Wahoo ou OsmAnd : sport walk, 1 point gardé
      sur 1800, 0 m (`essais/gpx_notype.dart`).
    - Même cas à 8 m/s : 1 point sur 601 (`domaine/s1_stats.dart`).
    - Vélo de 20 km des fixtures sans type : 33 points sur 2923, 14,1 km (`ui/sport_probe_test.dart`).
    - FIT vélo lu en marche : 14 points sur 2864 (`domaine/s5_fit.dart`).
    - Archive Strava : `Alpine Ski`, `Nordic Ski`, `Inline Skate`, `Kayaking`, `Swim` et `Workout` donnent
      « marche ». Une descente de 9 km garde 1 point sur 600, soit 0 m (`essais/ski.dart`).
    - Garmin : un type inconnu donne le sport du FIT, sinon « marche ».
    - En enregistrement, choisir « Marche » par erreur pour du vélo donne 1 point et 0 m
      (`domaine/s10_misc.dart`).
  - **Premier point en (0, 0)** : une course d'1 h garde 1 point sur 3601 (`domaine/s7_clean.dart`).
  - **Trajet en voiture pendant un trou** :
    - deux `trkseg` séparés par 30 km : toute la 2e partie est perdue (3601 points sur 7202) ;
    - pause du chrono FIT avec 6 km de voiture : 790 s de marche perdues après la reprise, alors que le
      direct les garde (`fit.dart:77` : `cleanTrack` ignore les pauses).
  - **Tous les points à la même heure** : 1 point, 0 m.
- **Conséquences** :
  - L'activité est rangée « Marche, 0 km », ou avec la moitié du tracé.
  - `copyWith(sport:)` ne rend pas les points perdus, et l'interface ne permet pas de changer le sport.
  - Seul le cas Garmin « type inconnu = marche » est déjà noté pour S5 ; ni ses effets ni les autres cas ne le
    sont.
- **Correction** :
  - se recaler après quelques points refusés mais cohérents entre eux ;
  - oublier la référence de saut aux pauses et aux coupures `trkseg` ;
  - refuser (0, 0) ;
  - pour un sport inconnu, prendre le plafond le plus large et afficher « non précisé », jamais « marche » ;
  - lever `FormatException` s'il reste moins de 2 points ou si l'essentiel du tracé est retiré.

### 3.2 — grave — Un arrêt près du départ ou de l'arrivée gonfle le temps de segment
- **Où** : `lib/domain/src/segment_match.dart:155-164`. L'instant de passage est celui du point le plus proche
  du repère sur toute la visite de la zone de 25 m, arrêt compris.
- **Vérifié par essai** (`domaine/s3_segments.dart`) :
  - montée de 1000 m à 5 m/s, puis photo de 120 s à 4 m après l'arrivée : **270,0 s au lieu de 200** ;
  - 120 s d'attente juste avant le départ : **219,6 s**, et jusqu'à +120 s selon le bruit GPS.
  - On s'arrête justement au sommet, ou au feu du départ : le temps, le classement et le meilleur temps sont
    faux.
- **Correction** : prendre le franchissement de la perpendiculaire au segment, à ses deux extrémités.

### 3.3 — moyen — Les statistiques rangées n'utilisent pas le réglage de pause automatique de l'enregistrement
- **Où** :
  - `lib/data/activity_repository.dart:111-116` ;
  - `lib/record/recorder_service.dart:109` (le journal garde le réglage lu au Départ) ;
  - `lib/data/settings_repository.dart:87`, dont le texte dit « prise en compte à la prochaine sortie ».
- **Scénario** : Pierre coupe la pause automatique pendant une sortie, puis enregistre. L'écran de fin et le
  détail affichent alors un temps de déplacement et une allure moyenne différents.
- **Correction** : ranger une sortie enregistrée avec le réglage noté dans son journal.

### 3.4 — moyen — Pause automatique inopérante en marche et en rando quand le GPS est bruité (à confirmer sur de vraies traces)
- **Où** : `lib/domain/src/track_accumulator.dart:150`. Un segment plus rapide que 2 × le seuil casse la suite
  lente.
- **Essai** (`domaine/s1b_autopause.dart`, arrêt de 60 s, bruit de 2 m d'écart type) :
  - en marche, le temps de déplacement vaut 255 à 299 s au lieu de 240 ;
  - le vélo reste juste ;
  - les fixtures, au bruit très lisse, ne montrent pas le défaut.
- **Correction** : juger la suite lente sur la fenêtre glissante, et non segment par segment.

### 3.5 — moyen — Archive Strava aux en-têtes français refusée (à confirmer sur une vraie archive)
- **Où** : `lib/domain/formats/strava_archive.dart:60-68`. Seuls les en-têtes anglais sont reconnus, alors que
  les dates françaises le sont.
- **Essai** (`domaine/s4_formats.dart`) : l'en-tête `Nom de l'activité` donne `FormatException` « colonne
  « Activity Name » absente ».
- **À confirmer** : on ne sait pas si Strava traduit ces en-têtes.
- **Correction** : accepter aussi les libellés traduits.

### 3.6 — mineur — `garminSport` range la moto dans le vélo
- **Où** : `lib/data/garmin/garmin_activity.dart:96` (`contains('cycl')`).
- **Scénario** : une sortie `motorcycling` devient du vélo. Le plafond du vélo (30 m/s) retire tout passage au-delà
  de 108 km/h, et la distance est fausse.
- **Correction** : exclure `motor` avant de chercher les mots-clés du vélo.

### 3.7 — mineur — Sur la carte de chaleur, un segment qui franchit l'antiméridien fait le tour du globe
- **Où** : `lib/domain/heat.dart:72, 95-115`.
- **Essai** (`domaine/s6_heat_totals.dart`) : 2 km entre les longitudes 179,99 et −179,99 marquent 65 534
  cellules.
- **Correction** : prendre le plus court chemin en longitude.

### 3.8 — mineur — Un segment de longueur nulle est accepté
- **Où** : `lib/domain/segments.dart:145-164`.
- **Essai** (`domaine/s9_seg0.dart`) : 2 points pris pendant un arrêt font un segment de 0 m, sur lequel une
  autre sortie obtient 5 passages factices.
- **Correction** : `RangeError` en dessous d'une longueur minimale.

### 3.9 — mineur — Petits écarts de lecture GPX et de texte
- **Où et quoi** (vérifié dans `domaine/s4_formats.dart`) :
  - `gpx.dart:50` : un nom présent seulement dans `metadata/name` est ignoré ;
  - `xml_lite.dart:27` : les espaces au bord d'un nom sont rognés, donc l'aller-retour `toGpx` puis `parseGpx`
    n'est pas exact ;
  - `xml_lite.dart:85` : des octets NUL en fin de fichier font refuser le GPX ;
  - `activity_file.dart:47-50` : un GPX en ISO-8859-1 a un nom illisible, et un GPX en UTF-16 est refusé.
- **Correction** : lire `metadata/name` en secours, ne pas rogner le nom, ignorer les NUL de fin et respecter
  l'encodage déclaré.

### 3.10 — mineur — Une rando très lente donne un temps de déplacement de 0
- **Constat** : à 0,35 m/s pendant 1 h (seuil de la rando : 0,4 m/s), le déplacement vaut 0 et le 1er km est
  couvert « en 0 s » (`domaine/s1_stats.dart`).
- **Correction** : abaisser le seuil de la rando, ou afficher un tiret pour un kilomètre de temps nul.

## 4. Écarts à « rien d'inventé »

### 4.1 — moyen — Une vitesse inconnue s'affiche « 0,0 km/h » au vélo
- **Où** :
  - `lib/ui/record/during_view.dart:68` : avant le premier point, `LiveSnapshot.empty` ;
  - `lib/ui/record/finish_view.dart:127,171` : `_average` rend 0 quand le temps de déplacement est nul.
- **Constat** : l'allure affiche « – », et le détail de la même sortie affiche « – km/h ».
- **Correction** : afficher `unknownValue` si `pointCount == 0` ou si `moving == 0`.

### 4.2 — moyen — Le dénivelé par kilomètre affiche « 0 m » quand l'altitude manque
- **Où** :
  - `lib/domain/src/stats_compute.dart:39, 70-75, 93` : `filledElevations` recopie la dernière altitude
    connue ;
  - affichage par `lib/ui/activities/splits_table.dart:96`.
- **Essai** (`domaine/s1_stats.dart`) : avec une altitude seulement sur le 1er km, on obtient
  `eleDelta = [24.8, 0.0, 0.0]`.
- **Correction** : `eleDelta` vide (tiret) pour un kilomètre sans aucune altitude.

### 4.3 — mineur — D+ de la semaine : 0 au lieu d'inconnu, et total partiel non signalé
- **Où** :
  - `lib/domain/totals.dart:161`, imposé par le test « sans altitude : 0 » de `records_totals_test.dart` ;
  - `lib/ui/activities/activity_tile.dart:154-158` : une sortie sans altitude compte pour 0 dans la somme.
- **Correction** : `elevationGain` vide si aucune sortie n'a d'altitude, et somme marquée partielle si
  certaines n'en ont pas.

### 4.4 — mineur — La légende de la chaleur est fausse quand le maximum vaut 1
- **Où** : `lib/ui/heat/heat_screen.dart:179-194` et `heat_layer.dart:92`.
- **Constat** : la légende montre « 1 [pâle→plein] 1 », alors que toutes les cases sont pleines.
- **Correction** : une seule pastille quand le maximum vaut 1.

### 4.5 — mineur — Le tableau des kilomètres est approximatif
- **Où et quoi** :
  - `lib/ui/activities/splits_table.dart:58` : l'en-tête « Dénivelé » ne dit pas « GPS » ;
  - `:78` : un kilomètre sans vitesse connue reçoit une barre minimale de 2 %.
- **Correction** : écrire « Dénivelé (GPS) » et ne dessiner aucune barre sans vitesse.

### 4.6 — mineur — Le détail d'une sortie d'un seul point a des incohérences
- **Où** : `lib/ui/activities/detail_sections.dart:187-188, 198-211`.
- **Constat** (`ui/ui_probe_test.dart`, D) :
  - le détail dit « Pas d'altitude dans ce tracé » alors que le point en a une ;
  - le titre « Vitesse » est posé au-dessus d'une courbe vide.
- **Correction** : masquer les courbes sous 2 points et revoir le texte.

## 5. Robustesse de l'interface

### 5.1 — moyen — Un retour pendant « Créer le segment » ferme aussi l'écran d'en dessous
- **Où** : `lib/ui/activities/segment_create_screen.dart:66,73`. Le `navigator.pop` capturé avant l'attente
  arrive après le retour.
- **Vérifié par essai** (`ui/ui_probe_test.dart`, A) :
  - le détail de l'activité disparaît ;
  - le segment est quand même créé ;
  - le message « N passages » est perdu.
- **Correction** : faire `if (!mounted) return;` avant le `pop`, ou poser un `PopScope` tant que l'écran est
  occupé.

### 5.2 — moyen — Avec un coffre Garmin illisible, les écrans Réglages et Garmin restent vides
- **Où** :
  - `lib/ui/screens/settings_screen.dart:47` ;
  - `lib/ui/settings/garmin_screen.dart:41` ;
  - `lib/ui/widgets/reload_on_changes.dart:25-27`.
- **Scénario** :
  - `hasKey()` lève une `PlatformException`, qui se perd.
  - Les écrans n'affichent que leur titre. Import, Sauvegarde et pause automatique deviennent inaccessibles,
    et la clé ne peut être ni retirée ni remplacée.
  - Pourtant, `app_events.dart:84` prévoit ce cas.
- **Vérifié par essai** (`ui/ui_probe2_test.dart`).
- **Correction** : un `try` dans ces `reload`, qui traite la clé comme inconnue, et un état d'erreur dans
  `ReloadOnChanges`.

### 5.3 — moyen — Si la base ne s'ouvre pas, l'application reste sur l'écran de lancement
- **Où** : `lib/main.dart:11`, `lib/data/migrations.dart:73-74`.
- **Scénario** : la base est corrompue, ou un APK plus ancien est installé par-dessus une base migrée.
  `SillageStore.open` lève une erreur avant `runApp` : pas de message, et aucun moyen de restaurer.
- **Vérifié** dans le code.
- **Correction** : un écran d'erreur qui propose « Restaurer une sauvegarde », sans effacer la base.

### 5.4 — moyen — Un tracé illisible ou absent laisse le détail vide pour toujours
- **Où** : `lib/ui/activities/activity_detail_screen.dart:77-85`.
- **Scénario** :
  - `loadActivityDetail` lève une erreur qu'aucun `catch` ne prend : `_loaded` reste faux.
  - L'écran ne montre rien et la sortie ne peut même pas être supprimée.
- **Vérifié par essai** (`ui/ui_probe_test.dart`, C) : `FormatException: Tracé trop court.`, aucun texte
  affiché.
- **Correction** : un `try` dans `_load`, avec un message et le menu Supprimer.

### 5.5 — mineur — D'autres chargements n'ont pas d'état d'erreur
- **Où** :
  - `lib/ui/heat/heat_screen.dart:57-61` : rond de chargement sans fin ;
  - Progrès, Records, Segments et détail de segment, qui passent par `reload_on_changes.dart` ;
  - `ReloadOnChanges` n'a pas de numéro de génération : une relecture ancienne peut écraser une récente (à
    confirmer).
- **Correction** : un état d'erreur commun dans `ReloadOnChanges`, plus un numéro de génération.

### 5.6 — mineur — Des erreurs d'action se perdent (`unawaited`, sans `catch`)
- **Où** :
  - `lib/ui/activities/activity_detail_screen.dart:100` (renommer) et `:118` (supprimer après le `pop` : pas
    de message et la sortie reste) ;
  - `lib/ui/segments/segment_detail_screen.dart:64,67` ;
  - `lib/ui/settings/garmin_screen.dart:64,99,112` ;
  - `lib/ui/screens/settings_screen.dart:80,94` ;
  - `lib/ui/activities/activities_screen.dart:83`.
- **Côté Garmin** :
  - `lib/data/garmin/garmin_sync.dart:171-207, 233-249` n'attrape que `GarminException`. Une base fermée
    (1.1), un disque plein ou un coffre en erreur font sortir l'exception de `sync()` et de `verify()`.
  - L'état n'est alors pas mis à jour, ce qui contredit « aucune exception ne remonte à l'écran ».
- **Correction** : un `catch` qui montre un message ; dans `_run`, ranger tout autre échec comme une erreur
  Garmin.

### 5.7 — mineur — « Retirer » la clé n'arrête pas la synchro en cours
- **Où** : `lib/data/garmin/garmin_sync.dart:125-131, 154`.
- **Scénario** :
  - La synchro continue avec l'ancienne clé, y compris en refaisant un échange, jusqu'à 50 téléchargements.
  - À la fin, elle écrit « dernière synchro réussie ».
- **Correction** : un drapeau d'annulation vérifié entre deux sorties.

### 5.8 — mineur — La perte du GPS en cours de sortie n'est pas signalée
- **Où** : `lib/record/recorder_service.dart:217-231`. Le minuteur de silence n'est armé qu'à l'ouverture du
  flux, et `onDone` n'est pas traité.
- **Scénario** : le flux se tait ou se ferme en pleine sortie. Le chrono s'arrête au bout de 3 s, sans message,
  et la fin de la sortie manque.
- **Correction** : réarmer le minuteur à chaque point (par exemple : 30 s sans point → « GPS perdu ») et
  traiter `onDone`.

### 5.9 — mineur — « Terminer » en pause avec un disque plein laisse le GPS allumé (à confirmer)
- **Où** : `lib/record/recorder_service.dart:177-182`. `_journal!.resume` passe avant `_stop()`.
- **Scénario** : si l'écriture échoue, l'exception sort avant l'arrêt. Le service de premier plan continue et
  l'état reste « en pause ».
- **Correction** : appeler `_stop()` dans un `finally`.

### 5.10 — mineur — Un double appui ouvre deux sélecteurs de fichiers (à confirmer)
- **Où** : `lib/ui/settings/import_screen.dart:79,142` et `backup_screen.dart:64`. `pickFiles` et `pickFile`
  sont appelés avant de passer en occupé, et hors `try`.
- **Scénario** : le second appel renvoie l'erreur `already_active`, qui n'est pas attrapée.
- **Correction** : passer en occupé avant d'ouvrir le sélecteur, à l'intérieur du `try`.

### 5.11 — mineur — Les totaux de la semaine restent périmés
- **Où** : `lib/ui/activities/activities_screen.dart:71,170`. `DateTime.now()` n'est lu qu'au chargement.
- **Scénario** : l'application rouverte un lundi montre encore la semaine passée sous « Cette semaine ».
- **Correction** : recalculer au retour au premier plan.

### 5.12 — mineur — Des travaux lourds tournent sur le fil de l'interface
- **Où** :
  - `lib/ui/activities/activity_actions.dart:31-33` : `toGpx` et l'écriture sont synchrones. Le dossier
    `export/` n'est jamais nettoyé, et ce chemin n'est pas testé ;
  - `lib/data/store.dart:102,107` : écriture du tracé avec fsync à chaque import, et décodage à chaque
    `changes` tant que le détail est ouvert ;
  - `lib/record/recorder_service.dart:95` : `pending()` rejoue tout le journal au lancement ;
  - `lib/ui/settings/import_screen.dart:166` : suppression récursive synchrone ;
  - `lib/ui/record/live_map.dart:55` : toute la liste de `LatLng` est recréée à chaque point.
- **À confirmer** sur le téléphone.
- **Correction** : passer `toGpx`, le décodage et la relecture du journal en isolat, et faire une carte
  incrémentale.

### 5.13 — mineur — Le sélecteur de date d'expiration peut échouer (à confirmer)
- **Où** : `lib/ui/settings/garmin_screen.dart:106-111`.
- **Scénario** : une date saisie plus ancienne que `DateTime(now.year - 1)` donne `initialDate < firstDate`,
  ce qui déclenche une assertion.
- **Correction** : borner `initialDate`.

## 6. Règles du projet

### 6.1 — mineur — Des textes hors ARB s'affichent à l'écran
- **Exceptions brutes `'$e'`**, souvent en anglais :
  - `activities_screen.dart:115`, `activity_detail_screen.dart:105`, `segment_create_screen.dart:77` ;
  - `import_screen.dart:90,125,164`, `backup_screen.dart:57,87`, `record_screen.dart:190`.
- **Messages français écrits dans `data` ou `domain`, affichés tels quels** :
  - `backup.dart:129,179,191,197,200,223` ;
  - `gpx.dart:31,44`, `tcx.dart:28,31,41`, `fit.dart:64` ;
  - `activity_file.dart:37,44`, `strava_archive.dart:59,63,77`.
- **Libellé** `'garmin-${a.id}'` (`garmin_sync.dart:230`).
- **Correction** : des codes d'erreur traduits par l'ARB.

### 6.2 — mineur — Des tailles et une opacité sont écrites hors de `tokens.dart`
- **Où** :
  - `profile_chart.dart:89` : `withValues(alpha: 0.12)` au lieu de `SillageOpacity` ;
  - `profile_chart.dart:152` : `strokeWidth = 1` ;
  - `segment_create_screen.dart:159` : `strokeWidth: 2` ;
  - `segment_map.dart:49` : `maxZoom: 17` ;
  - `heat_screen.dart:126` : `minZoom: 2`.
- **Correction** : déplacer ces valeurs dans `SillageSizes` et `SillageOpacity`.

### 6.3 — mineur — Du code et des clés ARB sont en double
- **Où** : `lib/ui/progress/records_screen.dart:134-141` duplique `activity_text.dart:24-33`.
- **Clés en double** :
  - `recordsMile` et `activityRecordMile` ;
  - `recordsHalfMarathon` et `activityRecordHalf` ;
  - `recordsMarathon` et `activityRecordMarathon`.
- **Correction** : une seule fonction et une seule clé par distance.

## 7. Tests

### 7.1 — mineur — Des tests verrouillent un défaut
- `test/domain/archive_test.dart` impose que « Swim » et un type vide donnent « marche » (3.1).
- `test/domain/records_totals_test.dart` impose « sans altitude : 0 » (4.3).
- **Correction** : réécrire ces attentes avec la correction.

### 7.2 — mineur — Des tests ne vérifient rien
- `test/domain/live_test.dart` (« rejouer les mêmes appels ») compare deux rejeux identiques.
- `test/ui/activities_screen_test.dart:183` (« le fichier écrit relit les mêmes points ») n'écrit aucun
  fichier : la doublure capture l'`Activity`, et `shareGpxFile` ne s'exécute jamais.
- **Correction** : comparer au calcul d'origine, et exercer la vraie écriture dans un dossier temporaire.

### 7.3 — mineur — Des tolérances sont trop larges
- `fit_test` vélo : ±1 %, soit ±200 m.
- `stats_test` : ±3,5 m de D+ sur des valeurs de 6 m.
- **Correction** : resserrer ces tolérances autour des valeurs de référence.

### Manque de tests (à ajouter avec les corrections)
- **Données** :
  - restauration interrompue ou en échec pendant l'échange ;
  - restauration pendant une synchro ;
  - sortie Garmin arrivée en retard ;
  - journal aux octets invalides ;
  - enregistrement après un arrêt (doublon) ;
  - plafond de taille d'un partage ;
  - zip à forte compression.
- **Domaine** :
  - sport absent sur une sortie rapide, premier point aberrant, trous en voiture ;
  - pause automatique en marche ou en rando bruitée ;
  - arrêt près d'une extrémité de segment ; segment en boucle, court ou nul ;
  - altitude partielle ; antiméridien ; en-têtes CSV traduits ;
  - changement d'heure des totaux, qui n'est testé que si la machine est dans un fuseau qui en a un.
- **Interface** :
  - retour pendant un import ou une création de segment ;
  - tracé illisible ; coffre illisible ;
  - échec d'export, de création de segment, de suppression ou de renommage ;
  - chiffres du vélo pendant la sortie et à la fin ;
  - sortie d'un seul point ;
  - légende de la chaleur.

## Vérifié et trouvé correct

- **Journal** :
  - chaque ligne est écrite sans tampon ;
  - fsync toutes les 10 lignes et à chaque pause ;
  - une dernière ligne coupée est ignorée, et la réouverture repart sur une ligne neuve ;
  - les nombres sont relus à l'identique, et les NUL en fin de fichier sont ignorés (essai).
- **Reprise** :
  - l'interruption devient une pause manuelle (rien d'inventé) ;
  - le journal n'est supprimé qu'après la mise en base ou un abandon ;
  - Départ ne peut pas écraser un journal en attente ;
  - `LiveTracker` donne les mêmes chiffres que `computeStats` sur 2998 cas aléatoires, et le rejeu du
    journal est identique.
- **Tracés** :
  - écriture atomique : `.tmp` vidé sur disque, puis renommé ;
  - relus avant le calcul des statistiques ;
  - une valeur hors format (altitude 1e300, précision négative) est refusée par la relecture, au lieu d'être
    rangée corrompue (`essais/codec.dart`).
- **Base** :
  - migrations faites en transaction, avec `user_version` ;
  - une base plus récente est refusée ;
  - `foreign_keys` est actif ;
  - supprimer une activité ou un segment efface ses passages, en transaction.
- **Restauration** :
  - seuls `sillage.db` et `tracks/<16 hex>.trk` sont extraits ;
  - la base extraite est ouverte et migrée avant l'échange ;
  - une sauvegarde plus récente est refusée.
- **Archive Strava zip** :
  - seuls `activities.csv` et `activities/<fichier>` sont extraits, sans `..`, sous-dossier ni fichier caché ;
  - l'écriture reste dans le dossier de travail.
- **Clé Garmin** :
  - elle vit dans le coffre Android (préférences chiffrées par le Keystore), exclu des sauvegardes et du
    transfert Android ;
  - elle n'apparaît jamais dans SQLite, le `.sillage`, un `toString`, une erreur ou un journal ;
  - le champ de saisie est masqué, sans suggestions ;
  - le jeton reste en mémoire seulement.
- **API Garmin** :
  - JSON lu en UTF-8 (`http` 1.6) ;
  - `Retry-After` lu en secondes ou en date ;
  - un jeton refusé déclenche un seul nouvel échange ;
  - un 429 long arrête la synchro et fixe la prochaine tentative.
- **Doublons** : même sport, départ à 60 s près, y compris dans un même lot.
- **Manifeste** :
  - une seule activité exportée ;
  - `VIEW` limité au schéma `content:` ;
  - toutes les permissions servent, et il n'y a pas d'`ACCESS_BACKGROUND_LOCATION` ;
  - dans le manifeste fusionné, les composants des paquets ne sont pas exportés (sauf `ProfileInstallReceiver`,
    protégé par `DUMP`).
- **Partage** :
  - le nom est réduit à son dernier segment, `\` est remplacé et les points de tête sont retirés ;
  - l'extension est contrôlée avant toute lecture ;
  - la copie se fait hors du fil de l'interface, et les copies sont supprimées après l'import.
- **Service de premier plan** :
  - il est coupé à la fin et à l'abandon ;
  - l'aperçu GPS est fermé avant le Départ.
- **Domaine** :
  - `bestEfforts` est égal au calcul exhaustif ;
  - segments : boucle, segment de 20 m, sens inverse, double passage et point toutes les 20 s sont justes ;
  - totaux : la semaine commence le lundi en heure de Paris, changement d'heure compris ;
  - lecture des dates ISO et Strava ;
  - lecteur XML : CDATA, entités, `gpxtpx:hr` et `ns3:hr` ;
  - `toGpx` échappe correctement ;
  - lecteur FIT : semicercles, époque 1989, altitude, sentinelles, horodatage compressé, boutisme, CRC ;
  - toute erreur d'un lecteur devient une `FormatException` ;
  - règles d'égalité des records.
- **Règles** :
  - aucun fichier de plus de 300 lignes (hors fichiers générés) ;
  - imports conformes aux couches ;
  - aucune couleur hors `tokens.dart` ;
  - aucun `Text('…')` en dur ;
  - clés ARB toutes utilisées, aucune manquante ;
  - dépendances toutes justifiées.
- **Affichage des inconnues** : D+ et D− marqués « (GPS) » sauf en 4.5, et tiret pour D+, D−, vitesse ou
  allure max, allure à vitesse nulle et cardio absent.
- **Ressources** : contrôleurs, minuteurs, abonnements, `OsmTiles` et observateurs sont libérés, et les
  `setState` placés après un `await` sont protégés.
