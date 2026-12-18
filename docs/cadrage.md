# Sillage — cadrage

Lancé le 09-12-2026 à la demande de Pierre : « Recréer un Strava à nous, de A à Z » (test des capacités de Claude
en chef de projet, développeurs sous-agents). Nom de travail, révisable avant toute publication.

## Pitch

Une application Android qui enregistre tes sorties (course, vélo, marche, randonnée) au GPS et les analyse :
carte, allure, découpage par kilomètre, dénivelé, records personnels, segments, carte de chaleur de tous tes
parcours. 100 % locale : pas de compte, pas de serveur, pas de réseau social.

## Décisions de départ (chef de projet)

- **Flutter, Android d'abord** : c'est la pile des autres applications de Pierre (Mollo, ReapIt, Pocket-Dart).
  Enregistrer écran éteint exige une vraie application ; une page web publiée ne peut pas lire la position.
- **Locale** : base SQLite sur le téléphone, sauvegarde et restauration par fichier.
- **Formats ouverts** : export GPX ; import GPX, TCX et FIT (compressés `.gz` ou non), dont l'**archive de compte
  Strava** (le dossier que Strava fournit sur demande). C'est la seule passerelle avec Strava : pas d'API, pas de
  rétro-ingénierie.
- **Cartes** : tuiles OpenStreetMap avec attribution visible, pour l'usage personnel. Leur politique interdit une
  application distribuée sans accord : changer de fournisseur avant toute publication (décision 002).
- **Identité propre** : nom, couleurs et écrans originaux, rien de Strava (ni orange, ni logo, ni textes).
- **Rien d'inventé à l'écran** : chaque chiffre vient du GPS, d'un fichier importé ou d'une formule annoncée.
  Calories et charge : seulement celles de la montre, annoncées comme telles (décision 005). Le dénivelé dit d'où il vient : GPS, ou Garmin (décision 007).
- **Style épuré** : peu de blocs par écran. Les statistiques d'une sortie sont toutes visibles, en liste, sans
  repli (demande de Pierre, 18-12).

## Périmètre V1

- Enregistrer : choix du sport, départ, chrono, distance, allure ou vitesse, dénivelé, mini-carte ; pause,
  reprise, pause automatique ; écran éteint et application en arrière-plan ; reprise après arrêt brutal de
  l'application (journal sur disque).
- Activités : liste avec totaux de la semaine ; détail avec carte du tracé, chiffres clés, kilomètres, profil
  d'altitude, courbe d'allure, records battus, passages sur segments ; renommer, supprimer, exporter en GPX.
- Progrès : volume par semaine (12 semaines), records personnels par distance et par sport.
- Segments : créer un segment à partir d'une portion d'activité ; détection automatique dans les activités
  enregistrées et importées ; classement de ses propres passages.
- Carte de chaleur de tous les tracés, filtrable par sport.
- **Sorties de la montre Garmin** récupérées automatiquement (API personnelle Garmin, décision 003) ; import
  d'un fichier partagé depuis une autre application.
- Import de fichiers et de l'archive Strava ; sauvegarde et restauration complètes.
- Réglages : pause automatique, sport par défaut, import, sauvegarde.

Hors V1 : capteurs Bluetooth (cardio, puissance), montre, partage, comptes, social, cartes hors ligne. (Circuits proposés : ajoutés en 0.5.0,
décision 008, seule fonction qui envoie la position de départ à un service.)

## Critères de réussite

1. Domaine en Dart pur couvert par des tests : distances de référence, kilomètres, dénivelé, pause automatique,
   records, segments, aller-retour GPX, lecture d'un FIT et d'un TCX réels.
2. Enregistrement sur l'émulateur : un parcours rejoué au GPS simulé, à vitesse réelle, donne une distance à
   moins de 2 % de la référence, y compris écran éteint et application en arrière-plan ; une coupure brutale de
   l'application ne perd pas la sortie.
3. Import : un échantillon d'archive Strava (GPX, TCX, FIT compressés) arrive entier, noms et sports compris.
4. Garmin : une sortie faite avec la montre apparaît dans Sillage à l'ouverture, tracé et cardio compris.
5. Segments : un segment créé sur une sortie est retrouvé dans les autres passages, temps juste à 1 s près.
6. Tenue en charge : 1 000 activités → liste fluide, carte de chaleur en moins de 2 s.
7. `dart format`, `dart analyze --fatal-infos` et `flutter test` au vert ; fichiers de 300 lignes au plus.
8. Relecture indépendante faite, défauts graves et moyens corrigés.
9. Application installée sur l'émulateur, captures de chaque écran. Installation sur le Pixel : seulement avec
   l'accord de Pierre.

## Organisation

Claude chef de projet ; développeurs sous-agents en worktrees git, deux en parallèle au plus ; un relecteur
indépendant en lecture seule. Dépôt local. Push, dépôt distant et installation sur le téléphone : accord de Pierre.
