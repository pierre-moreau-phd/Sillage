# Sillage — essai complet S4 sur l'émulateur

- Version : `main` à 3d6ff5f, APK de publication arm64 construit avec `--dart-define=SILLAGE_MESURE=true` (seul effet : temps de la carte de chaleur écrit dans le journal).
- Émulateur : `emulator-5554`, Android 16, 1080×2400. Essai du 09-12 à 23:20 au 10-12 à 01:25.
- Captures : prises pendant l'essai, gardées hors du dépôt (certaines montrent de vraies sorties Garmin) ; une sélection sur données d'essai est dans `docs/captures/`.
- Journal Android surveillé pendant tout l'essai : **aucune exception Flutter, aucun plantage, aucun ANR**. Les deux seuls arrêts sont les `am force-stop` voulus.
- Dépôt : aucun fichier suivi modifié, rien commité. Les outils d'essai sont hors du dépôt, dans le dossier de travail (`rejeu/`, `calc/`, `fabrique/`).

## Bilan

**0 grave, 4 moyens, 12 mineurs.** Les défauts déjà connus (liste S5 de `reprendre-ici.md`) sont rangés à part et ne sont pas comptés.

## Critères

| Critère | Mesuré | Valeur |
| --- | --- | --- |
| 2. Enregistrement à moins de 2 % ; écran éteint et arrière-plan ; arrêt brutal sans perte | oui | Parcours de 1 km rejoué à vitesse réelle, avec 30 s en arrière-plan, une pause manuelle de 35 s et l'écran éteint 60 s. **Distance : 1,00 km**. Le tracé entier mesure 1000 m sur l'écran de segment (arrondi au mètre). Le record de 1 km n'est pas attribué, donc la distance est entre 995 et 1000 m : **écart ≤ 0,5 %** avec la référence (1000,0 m sans bruit ; 1009,7 m avec bruit). **Durée de déplacement : 5:27** pour 5:30 théoriques (−3 s). Temps total : 6:29. **Arrêt brutal** : la sortie est gardée (0,27 km au moment de l'arrêt) et la reprise est proposée à la relance. Résultat final : 0,91 km et 4:57, ce qui correspond aux 29 s d'arrêt comptées comme une pause (attendu : environ 0,91 km et 5:01). **Tenu.** |
| 3. Archive Strava entière, noms et sports compris | oui | Archive en zip construite depuis `test/fixtures/archive_strava/`. Résultat : **3 importées**, 1 doublon, 1 ligne omise. Le doublon (12000000005) a le même départ que 12000000003 : c'est la règle des 60 s. La ligne omise (marche saisie à la main) n'a pas de fichier. Noms justes, y compris `Sortie "longue", aller-retour`. Sports justes (Course, Vélo). Le `.tcx.gz` et le `.fit.gz` sont lus. Le TCX a la cardio (moyenne 145, max 154). **Tenu.** Remarque : le cas 12000000005 (GPX sans `type`, sport pris dans le CSV) ne peut pas être essayé dans l'application, puisqu'il tombe toujours en doublon. |
| 4. Sortie Garmin avec tracé et cardio | oui | Clé acceptée : **2 sorties ajoutées**, 2 séances sans tracé ignorées. Le tracé est sur la carte, la cardio moyenne et max sont présentes (83, 84). Synchro vérifiée à l'ouverture (relance de 01:15), avec le bouton de synchro et en tirant la liste (« Aucune nouvelle sortie Garmin »). Clé retirée à la fin. **Tenu.** |
| 5. Segment retrouvé, temps juste à 1 s près | oui | Segment créé à l'écran sur la portion commune de A : 803 m, points 270 à 485. Temps affichés : A 3:35, B 4:11, C 4:48. Recalculés hors de l'application par le code du domaine, sur les mêmes points (803,10 m) : **A 215,00 s ; B 251,92 s pour 250,83 théoriques (+1,09 s) ; C 288,19 s pour 286,67 (+1,52 s)**. **Non tenu sur cet essai**, voir M1. |
| 6. 1 000 activités : liste fluide, chaleur en moins de 2 s | oui | Sauvegarde de 1000 sorties (1 226 033 points) fabriquée par le code de données de Sillage, puis restaurée dans l'application en 3,3 s environ. **Liste** pendant 5 glissements : 62 intervalles d'image, moyenne 16,7 ms, médiane 16,7 ms, max 17,9 ms, **0 au-delà de 20 ms**. **Carte de chaleur** : **196, 211 et 222 ms** pour 26 459 cases. **Tenu.** |
| 9. Installée sur l'émulateur, captures de chaque écran | oui | 118 captures, chaque écran en clair et 5 en sombre. Le Pixel n'a pas été touché. **Tenu.** |

## Défauts moyens

### M1 — Critère 5 dépassé sur un segment créé à l'écran
- Écran : Segment, Classement (57, 64), créé depuis « Nouveau segment » (53, 56).
- Étapes :
  1. Importer `course_portion_a.gpx`, `course_portion_b.fit` et `course_portion_c.gpx`.
  2. Ouvrir A, puis Actions > Créer un segment.
  3. Poser les curseurs au plus près de la portion commune (Début 1,00 km, Fin 1,80 km, 803 m).
  4. Nommer le segment et le créer.
- Attendu : les temps de B et C à 1 s près de la théorie. Pour ces points de A, la théorie donne B = 215 × 7/6 = 250,83 s et C = 215 × 4/3 = 286,67 s.
- Obtenu : B 251,92 s (+1,09 s) et C 288,19 s (+1,52 s). L'écran affiche 4:11 et 4:48.
- Six autres bornes ont été recalculées hors de l'application avec `findEfforts`. Écarts : B de −0,84 à +1,09 s ; C de +0,38 à +1,52 s, toujours positif. 4 cas sur 12 dépassent 1 s.
- Hypothèse : le bruit GPS de chaque extrémité (environ 1,5 m, soit 0,4 à 0,5 s) suffit à franchir la marge. Les extrémités prises au point le plus proche y ajoutent peut-être un biais. Le critère ou la méthode est à revoir (interpolation des extrémités, déjà notée pour S5).

### M2 — Carte de chaleur presque vide quand les sorties sont dans deux villes
- Écran : Progrès > Carte de chaleur (107, 107b, 107c, 108).
- Étapes : avoir des sorties dans une autre ville (Garmin) et au bois de Vincennes, puis ouvrir la carte de chaleur.
- Attendu : des traces visibles, ou un cadrage sur la zone la plus fréquentée.
- Obtenu : le cadrage englobe les deux villes, au zoom 9 environ. Les cases de 100 m ne font plus que quelques pixels rose pâle, collées aux bords. Celle de Vincennes est en bas, à moitié sous la légende et l'attribution. On croit la carte vide. Le rose clair du thème sombre (107) est encore moins lisible sur les tuiles claires.

### M3 — Sauvegarde et export GPX : impossible de garder le fichier sur le téléphone
- Écran : Réglages > Sauvegarde > « Créer et partager » (69) ; Détail > Actions > Exporter en GPX (27).
- Étapes : créer une sauvegarde ou exporter une sortie.
- Attendu : pouvoir enregistrer le fichier quelque part, par exemple dans Téléchargements via « Enregistrer sous… » (`ACTION_CREATE_DOCUMENT`).
- Obtenu : la seule issue est la feuille de partage. Sur l'émulateur, elle ne propose que Quick Share et Sillage. Le `.sillage` et le GPX ne peuvent donc être gardés nulle part, et les sauvegardes précédentes sont effacées du dossier temporaire. Sur un téléphone sans Drive ni appli de fichiers qui accepte un partage, il n'y a aucune sauvegarde possible.
- Conséquence pour l'essai : l'aller-retour « créer puis restaurer » n'a pas pu se faire avec un fichier créé par l'application. La restauration a été vérifiée avec un `.sillage` fabriqué par le code de données de Sillage (`BackupService.export`). Déroulé :
  1. Restaurer : 6 activités, segment avec ses 3 passages, sport « Vélo ».
  2. Supprimer 2 sorties et le segment, passer le sport à « Randonnée ».
  3. Restaurer de nouveau : **tout revient** (73 à 78).

### M4 — Écran Sauvegarde bloqué après un partage vers Sillage lui-même
- Écran : Réglages > Sauvegarde (69, 70, 71).
- Étapes :
  1. Toucher « Créer et partager une sauvegarde ».
  2. Choisir **Sillage** dans la feuille de partage.
  3. L'écran « Fichier reçu » s'ouvre et refuse le fichier. Toucher Retour.
- Attendu : les boutons de nouveau actifs. Mieux : Sillage ne se propose pas pour son propre `.sillage`, ou il propose de le restaurer.
- Obtenu : la barre de progression tourne sans fin et les deux boutons restent grisés, même après 10 s. Il faut quitter l'écran puis y revenir. Fermer la feuille de partage par Retour ne pose pas ce problème. Le refus dit « Pas un fichier GPX, TCX ou FIT : non lu », sans orienter vers Restaurer.

## Défauts mineurs

### m1 — Records en temps écoulé, sans le dire
- Écrans : Détail « Boucle du bois » (37) ; Records (62).
- Étapes : importer la boucle de 5 km (arrêt de 20 s) et le vélo de 20 km (arrêt de 60 s), puis ouvrir Records.
- Attendu : des temps cohérents avec la durée affichée de la sortie, ou une mention « temps écoulé ».
- Obtenu : record 5 km = 25:28 alors que la sortie fait 5,03 km en 25:17. Record vélo 20 km = 48:41 alors que la liste affiche 20,00 km en 47:42. Le calcul `bestEfforts` est fait sur le temps écoulé, mais rien ne l'annonce.

### m2 — Le chrono recule quand la pause automatique se déclenche
- Écran : Enregistrer, pendant (18, puis 19).
- Étapes : laisser le rejeu finir et rester immobile.
- Attendu : le chrono s'arrête.
- Obtenu : il passe de 5:32 à 5:27, puis « Pause auto » s'affiche. Les secondes d'arrêt sont retirées après coup.

### m3 — L'aide « Garde le doigt appuyé sur Terminer » cache les boutons
- Écran : Enregistrer, pendant (19).
- Étapes : toucher brièvement Terminer.
- Attendu : une aide qui laisse voir le bouton concerné.
- Obtenu : le bandeau du bas couvre Pause et Terminer pendant environ 4 s.

### m4 — « Allure la plus rapide (sur 10 s) » faussée par le départ
- Écran : Détail > Autres chiffres et Courbes (99, 25).
- Étapes : enregistrer le parcours de 1 km, à 5:30 /km constant, puis ouvrir le détail.
- Attendu : environ 5:00 au plus vite, compte tenu du bruit GPS.
- Obtenu : 4:08 /km sur l'essai avec arrêt brutal. La courbe d'allure montre un pic de 3:59 dès le départ. Le premier essai donnait 4:52. Ce défaut est lié à la courbe bruitée, déjà connue.

### m5 — Accessibilité : chiffres figés pendant l'enregistrement
- Écran : Enregistrer, pendant (12, 14, 87).
- Étapes : enregistrer, puis lire l'arbre d'accessibilité (`uiautomator dump`).
- Attendu : chrono et distance à jour, comme à l'écran.
- Obtenu : l'arbre garde « 0:01 / 0,00 km » ou « 0:02 / 0,01 km » alors que l'écran montre 1:01 / 0,19 km et 1:40 / 0,32 km. TalkBack lirait des chiffres faux. Autre point : le menu du détail de segment s'appelle « Afficher le menu », alors que celui du détail d'activité s'appelle « Actions ».

### m6 — Garmin : « Vérifier » avec le champ vide
- Écran : Réglages > Garmin (05b).
- Étapes : sans clé rangée, toucher Vérifier avec le champ vide.
- Attendu : « Colle d'abord ta clé », ou un bouton inactif.
- Obtenu : « Clé non vérifiée : clé refusée ou expirée ».

### m7 — Rapport d'archive Strava : une ligne disparaît sans explication
- Écran : Importer, rapport (35).
- Étapes : importer l'archive, qui contient 5 lignes.
- Attendu : la ligne sans fichier (activité saisie à la main) est signalée.
- Obtenu : « 3 sorties importées, 1 doublon ignoré ». La 5e ligne n'est pas mentionnée.

### m8 — Archive Strava partagée vers Sillage : refus sans piste
- Écran : « Fichier reçu » (51).
- Étapes : depuis Fichiers, partager `export_strava.zip` et un GPX vers Sillage.
- Attendu : orienter vers Importer > Archive Strava, et un titre au pluriel.
- Obtenu : « Pas un fichier GPX, TCX ou FIT : non lu » ; le titre reste « Fichier reçu » pour 2 fichiers.

### m9 — Après une restauration, l'onglet Enregistrer garde l'ancien sport
- Écran : Enregistrer (79).
- Étapes :
  1. Choisir « Randonnée » dans Réglages.
  2. Restaurer une sauvegarde dont le sport est « Vélo ».
  3. Ouvrir Enregistrer.
- Attendu : « Vélo » sélectionné, comme dans Réglages.
- Obtenu : « Randonnée » reste sélectionné.

### m10 — Légende de la carte de chaleur
- Écran : Carte de chaleur (66, 68, 110).
- Obtenu :
  - la poignée de navigation système passe sur la légende, qui ne tient pas compte de la marge du bas ;
  - avec le filtre Vélo, la légende va de « 1 » à « 1 » sur un dégradé.
- Attendu : la légende au-dessus de la barre système ; « 1 sortie par case » quand le maximum vaut 1.

### m11 — Une sortie Garmin est présentée comme un import
- Écran : Détail d'une sortie Garmin > Autres chiffres (84).
- Attendu : « Sortie de la montre Garmin ».
- Obtenu : « Importée d'un fichier FIT ».

### m12 — Typographie
- « Sauvegarde du 9 déc. 2026 : **1000** activités. » : attendu « 1 000 » (111).
- « Refusé : **Ce** FIT n'a aucune position GPS (…) : Sillage ne garde… » : majuscule après deux-points et deux deux-points dans la phrase (43).

## Défauts connus, revus (non comptés)

- Courbe d'allure bruitée, avec des pics verticaux (24, 39, 84).
- Axes des courbes : la graduation du bas n'a pas d'unité (« 6:03 », « 1 ») ; un axe d'altitude descend à « −1 m » pour un profil à environ 4 m (24, 99).
- D+ : sur le premier enregistrement, l'altitude reçue de l'émulateur est plate (D+ 0 m, 24). À vérifier sur un téléphone.
- « 0:00 /km » pour 0 km : non reproduit (aucune sortie de 0 km).

## Ce qui marche (sans défaut relevé)

- Premier lancement : états vides clairs dans Activités et Progrès. La position approximative est refusée avec un bouton vers les réglages. Les autorisations sont relues au retour (08b, 09).
- Enregistrement :
  - la notification « Sillage enregistre » est présente (13) ;
  - l'enregistrement continue en arrière-plan et écran éteint (14, 17) ;
  - la pause manuelle affiche « – /km » (15) ;
  - Terminer demande un appui long ; l'écran de fin a Enregistrer et Supprimer, avec confirmation (20, 94).
- Activités :
  - totaux de la semaine justes (27,67 km et 1:24:48 pour la semaine du 2 nov., 59) ;
  - renommer, avec le bouton inactif si le nom est vide (30b, 31) ;
  - supprimer, avec confirmation et message (45, 46).
- Import : GPX, TCX et FIT en lot, avec doublons et erreur traduite (43) ; un TCX seul (47) ; partage depuis Fichiers (50).
- Progrès :
  - filtres de sport ;
  - barre touchée = sa semaine ;
  - filtre masqué quand il n'y a qu'un sport ;
  - segment : renommer et supprimer (65, 75, 76).
- Thème sombre propre (103 à 106). Thème clair remis à la fin.

## Conditions de l'essai (non attribuables à Sillage)

- **Place** : l'installation a d'abord échoué (`INSUFFICIENT_STORAGE`, 322 Mo libres). J'ai vidé les caches des applications (`pm trim-caches`), sans rien désinstaller d'autre que Sillage, puis l'installation a réussi.
- **Veille du Mac** : le Mac s'est mis en veille pendant les deux premiers essais d'arrêt brutal. Le rejeu a gelé 4 à 15 min, puis a envoyé ses points d'un coup : 0,88 km en 4:21, et 0,76 km en 0:23 (supprimée). Ces deux essais sont écartés. Le troisième, fait avec `caffeinate`, est propre : 330 points en 330 s. C'est lui qui figure plus haut.
- **Feuille de partage** de l'émulateur limitée à Quick Share et Sillage : le contenu du GPX exporté n'a pas pu être relu.
- **Garmin** : clé saisie depuis le trousseau, jamais affichée ni capturée, puis retirée. Après la dernière restauration, Réglages affiche « Ajoute ta clé ».

## État laissé

- Sillage installé, thème clair, clé Garmin absente.
- 6 activités d'essai et le segment « Portion (sauvegarde) » : la petite sauvegarde a été restaurée en dernier. Les sorties Garmin et les 1000 sorties de charge ne sont plus sur l'émulateur.
- `/sdcard/Download/` remis comme avant : seul le fichier qui y était déjà reste.
