# Sillage — plan et suivi

| Lot | Contenu | Dépend de | État |
| --- | --- | --- | --- |
| S0 | Squelette Flutter, dépendances, Android, contrat du domaine en signatures, coquille, outils | — | fait (50d9587) |
| S1 | Domaine : nettoyage, statistiques, direct, records, segments, chaleur, GPX/TCX/FIT, tests | S0 | fait (ea4605e) |
| S2 | Données (SQLite, tracés, sauvegarde) + enregistrement (GPS, service, journal) + écran Enregistrer | S0 | fait (9be7908) |
| S3a | Activités : liste, détail, carte, graphiques, export, création de segment | S1, S2 | fait (eb0d6c9) |
| S3b | Progrès, records, segments, carte de chaleur, import (archive Strava), réglages | S1, S2 | fait (144f469) |
| S3c | Synchronisation Garmin (API personnelle, décision 003) + import par partage Android | S1, S2 | fait (054f2b6) |
| S4 | Relecture indépendante + essai complet sur l'émulateur | S3 | fait (`docs/relecture-s4.md`, `docs/essai-s4.md`) |
| S5 | Corrections, captures, bilan | S4 | fait (cbf20ff) |
| S6 | Statistiques détaillées, tracé coloré, Bilan, Tendances (décision 005) | S5 | fait (0.2.0) |
| S7 | Distance de la montre, import de l'historique Garmin (décision 006) | S6 | fait (0.3.0) |
| S8 | Dénivelé de Garmin Connect (décision 007) | S7 | fait (0.4.0) |
| S9 | Onglets : Activités, Enregistrer, Progrès ; ouverture sur Activités ; Réglages depuis chaque onglet | S8 | fait |
| S10 | Circuits proposés selon la distance et le type (décision 008) | S9 | fait (0.5.0) |
| S11 | Statistiques d'une sortie en liste, sans repli | S9 | fait (0.5.0) |
| S12 | Circuit envoyé à la montre par Garmin Connect (décision 009) | S10 | fait (0.6.0) |
| S13 | Nouveau design des six écrans principaux (décision 010) | S12 | fait (0.7.0) |
| S5b | Derniers restes de la relecture (décision 004, vitesse max, codes d'erreur, tests) | S5 | fait (3929847) |

S1 et S2 en parallèle, puis S3a et S3b en parallèle, puis S3c (a besoin de la clé Garmin de Pierre pour l'essai réel).

## Journal

- 09-12 : S0 lancé. Cadrage, contrat (`docs/architecture.md`), décisions 001 et 002.
- 09-12 : Pierre enregistre avec une montre Garmin. Décision 003 : synchronisation par l'API personnelle Garmin
  (ouverte le 21-10-2026). Lot S3c ajouté.
- 09-12 : S0 livré et relu (8 tests, analyse propre, APK construit, coquille vérifiée sur capture, rejeu GPS
  vérifié). Fusionné. Versions bornées par Flutter 3.41 (`permission_handler` 12.0.3 : la 13 exige AGP 9).
  geolocator sur émulateur : `forceLocationManager: true`, flux démarré au Départ. Émulateur presque plein :
  décision du chef de projet, on travaille en APK de publication arm64 (16 Mo), on ne désinstalle rien.
- 09-12 : S1 et S2 lancés en parallèle. S2 code contre le contrat, puis fusionne `main` après S1 pour l'essai
  de bout en bout sur l'émulateur.
- 09-12 : **pause demandée par Pierre.** S1 et S2 ont commité leur travail en cours sur leurs branches (non
  fusionnées) ; état et reste à faire dans `docs/reprendre-ici.md`.
- 09-12 : reprise. S1 et S2 relancés sur leurs branches. Décision : `parseActivityFile(..., {Sport? sport})`
  (proposé par S2), le sport de `activities.csv` prime pour l'archive Strava.
- 09-12 : S1 livré et relu : 111 tests verts, analyse propre. Distances à moins de 1 % des références (surplus =
  bruit GPS) ; segments A/B/C 216,00 / 252,89 / 288,96 s (théorie 216 / 252 / 288 ; marge faible, due au bruit de A
  aux bouts) ; chaleur 1 000 activités en 0,13 s ; direct 10 800 points en 26 ms. FIT : écrivain de test conforme
  (petit et gros-boutiste, horodatage compressé, champ développeur). Fusionné. À surveiller en S4 : un premier point
  très faux fait rejeter les suivants jusqu'à ce que la vitesse redevienne plausible. Émulateur : `com.example.app`
  et `com.example.reapit` désinstallés avec l'accord de Pierre (place).
- 09-12 : S2 fusionné (9be7908, 165 tests). Essais sur l'émulateur, parcours de 1 km (1009,7 m, 5:30) rejoué à
  1 Hz : écran allumé 1,02 km / 5:27, écran éteint 1,01 km / 5:26, arrière-plan 1,01 km / 5:27, arrêt forcé
  puis reprise juste (le temps sans l'application compte en pause). « Enregistrer » aboutit hors réseau.
  Défauts : D+ à 0 sur l'émulateur (le fournisseur `fused` fige l'altitude ; à vérifier sur un téléphone),
  icône de notification = logo Flutter, tuiles non vérifiées (pas d'Internet sur l'émulateur).
- 09-12 : S3a et S3b lancés en parallèle.
- 09-12 : S3a fusionné (eb0d6c9, 179 tests). Liste avec 1 000 activités : 16,7 ms par image en moyenne sur
  l'émulateur (max 18,8 ms). Segment créé sur la portion commune : 216,00 / 252,89 / 288,96 s (attendu 216 /
  252 / 288 ; C n'a que 0,04 s de marge sur le critère 5). Restes : courbe d'allure bruitée (lissage 10 s),
  axes des deux courbes pas alignés, lien passage → écran segment à brancher avec S3b.
- 09-12 : S3b fusionné (144f469, 207 tests). Carte de chaleur, 1 000 activités : 0,30 à 0,33 s sur l'émulateur
  (critère 6). Archive Strava d'exemple : 3 importées + 1 doublon, comme attendu (critère 3). Icône de
  l'application et de notification faites. Restes : blocage d'import vu une fois, non reproduit ; allure
  « 0:00 /km » pour une sortie de 0 km sur l'écran de fin (doit être un tiret) ; notification en importance
  basse (pas d'icône dans la barre d'état).
- 09-12 : émulateur relancé avec `-dns-server 8.8.8.8,1.1.1.1` : il a Internet (DNS cassé avant). S3c lancé.
- 09-12 : S3c fusionné (054f2b6, 238 tests). Essai réel avec la clé de Pierre : 2 courses de la montre
  importées avec tracé, cardio et altitude (critère 4) ; 2 séances de musculation sans tracé comptées à part.
  Partage Android et « Ouvrir avec » faits ; tuiles OSM vérifiées. API confirmée (décision 003 mise à jour) ;
  l'API ne donne pas l'expiration de la clé (saisie facultative). Restes : type Garmin inconnu → marche par
  défaut (à trancher), sortie envoyée en retard manquée (recouvrement d'un jour seulement).
- 09-12 : S4 lancé : relecture indépendante (lecture seule) et essai complet sur l'émulateur, en parallèle.
- 10-12 : S5 (corrections de la relecture et de l'essai de S4). Graves et moyens des deux rapports corrigés,
  chacun avec un test ; mineurs peu coûteux corrigés, les autres listés avec leur raison dans le compte rendu.
  Tests : 302 verts (hors perf), analyse propre. Segments (M1) : la méthode du franchissement de la
  perpendiculaire donne les mêmes temps que l'ancienne sur l'essai (B 251,92 s, C 288,19 s) ; l'écart à la
  « théorie » vient du bruit des extrémités du tracé de A, d'où le segment est tiré (le segment dessiné mesure
  3,6 m de plus que le chemin vrai de A). Contre le temps vrai entre les extrémités dessinées : B −0,05 s,
  C +0,22 s ; 12 cas de bornes : moyenne ≈ 0, max 1,08 s (plancher du bruit √2·σ/v). « Sous 1 s partout » contre
  la théorie naïve est hors d'atteinte pour toute méthode (écart type 2σ/v ≈ 1 s). Un arrêt près d'une
  extrémité ne compte plus (photo de 70 s : 270 → 200 s). Émulateur : enregistrer GPX et sauvegarde vérifiés
  (fichiers écrits dans Téléchargements, restauration depuis ce fichier), partage vers Sillage lui-même sans
  blocage, carte de chaleur cadrée, sport retrouvé après restauration ; captures dans le dossier du lot.
- 10-12 : S5b (derniers restes de la relecture). Sauvegarde Android selon la décision 004 (rien dans le
  nuage, transfert d'appareil seulement pour base et tracés, coffre exclu) ; vitesse et allure max sur 30 s
  (le saut de bruit du départ ne pèse plus qu'un trentième) ; erreurs en codes traduits par l'ARB ; tracés
  manquants annoncés avant de restaurer ; totaux de la semaine relus au premier plan et à minuit ; actions
  lancées sans attendre protégées ; tests qui vérifient vraiment (direct contre `computeStats`, vraie écriture
  GPX) et tolérances resserrées (D+ au dixième, FIT vélo au centimètre). Émulateur : application fermée
  depuis les récentes en plein enregistrement → processus tué, reprise proposée par le journal à la
  réouverture, reprise vérifiée. Tests : 317 verts (hors perf), analyse propre.
- 10-12 : S5 et S5b fusionnés (a652a0b, 323 tests). Bilan écrit (`docs/bilan.md`), 20 captures dans
  `docs/captures/` (données d'essai seulement). Reste : essai sur le Pixel, avec l'accord de Pierre.
- 10-12 : installé sur le Pixel 8a de Pierre avec son accord (0.1.0, versionCode 1, construit depuis c48279f).
  Reste : vraie sortie avec Sillage et la montre en même temps.
- 10-12 : pause demandée par Pierre ; l'application sera retravaillée plus tard. README ajouté, doc à jour.
- 18-12 : S6, demandé par Pierre (« ça manque de stats », tracé coloré selon la vitesse). Version 0.2.0, 353 tests.
  Chiffres de la montre vérifiés un par un contre Garmin Connect sur la sortie du 16-12. Essai réel avec l'API :
  la relecture d'une sortie déjà rangée échouait (chrono lancé 83 s avant le premier point GPS) ; corrigé et testé.
  Mise à jour 0.1.0 → 0.2.0 essayée sur émulateur avec 11 sorties : rien de perdu. L'émulateur
  `Medium_Phone_API_36.1` est plein et n'a plus Sillage : essai fait sur un AVD temporaire, supprimé depuis.
- 18-12 : S7, accord de Pierre sur les deux points (historique Garmin, distance de la montre). Version 0.3.0,
  372 tests. Vérifié sur ses 107 sorties GPS et par un import réel ; parcours complet rejoué sur un émulateur
  temporaire (0.2.0 avec la clé → 0.3.0 → relecture → historique). Bilan ouvert sur le sport le plus pratiqué :
  « Tous » additionne les remontées mécaniques du ski.
- 19-12 : S13, maquettes validées par Pierre (« go fais les proposés »). Version 0.7.0, 410 tests hors perf, 6 de
  performance. Vu à l'émulateur et corrigé : titres de bloc coupés, courbe d'allure écrêtée, mention OpenStreetMap
  couverte en grands caractères, circuit mal cadré quand le panneau grandit, bouton Départ caché en paysage. Les tests
  d'écrans utilisent désormais la vraie police de l'application.
