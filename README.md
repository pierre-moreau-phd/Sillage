# Sillage

Application Android (Flutter) qui enregistre et analyse les sorties sportives au GPS, 100 % en local : sans
compte, sans serveur, sans réseau social.

<p>
  <img src="docs/captures/02-enregistrement-1min.png" width="200" alt="Enregistrement d'une sortie">
  <img src="docs/captures/06-liste-7-sorties.png" width="200" alt="Liste des activités">
  <img src="docs/captures/07-detail_courbes.png" width="200" alt="Détail d'une sortie et records battus">
  <img src="docs/captures/13-chaleur-tous.png" width="200" alt="Carte de chaleur">
</p>

<sub>Captures de la V1 (0.1.0) sur l'émulateur, avec des sorties d'essai synthétiques. Les écrans principaux ont été
redessinés en 0.7.0.</sub>

## Fonctions

- **Enregistrer** une sortie (course, vélo, marche, randonnée) au GPS, écran éteint : chrono, distance, allure ou
  vitesse, dénivelé, carte, pause automatique.
- **Analyser** : carte du tracé, découpage par kilomètre, courbes, records personnels, segments, progrès et
  tendances, carte de chaleur de tous les parcours.
- **Importer** des fichiers GPX, TCX et FIT (compressés ou non) et l'archive de compte Strava complète.
- **Garmin** : synchronisation des sorties de la montre par l'API personnelle officielle de Garmin Connect, avec
  les chiffres de la montre (cardio, VO2 max, dénivelé…). La clé reste dans le coffre Android.
- **Circuits** : boucles proposées selon la distance et la pratique (BRouter), envoyables vers la montre par
  Garmin Connect.
- **Exporter** une sortie en GPX ; sauvegarder et restaurer toutes les données dans un fichier `.sillage`.
- Thème clair et sombre. Règle de conception : rien d'inventé à l'écran, chaque chiffre vient du GPS, d'un fichier
  ou d'une formule annoncée.

## Statut

Version 0.7.0, pour un usage personnel ; développement arrêté en décembre 2026. Non publiée : les tuiles
OpenStreetMap, le serveur public BRouter et la clé Garmin sont utilisés dans un cadre personnel.

## Construire et tester

Flutter 3.41 / Dart 3.11.

```sh
flutter pub get
dart analyze --fatal-infos
flutter test --exclude-tags perf   # 410 tests (domaine, données, écrans)
flutter build apk --release --target-platform android-arm64
```

`flutter test --tags perf` lance en plus 6 tests de performance, dont les seuils dépendent de la machine.
Les données de test sont synthétiques (`dart run tool/parcours.dart`) ; `tool/rejouer_gpx.sh` rejoue un GPX sur
un émulateur Android.

## Structure

```
lib/domain/   logique en Dart pur : statistiques, records, segments, chaleur, lecteurs GPX/TCX/FIT
lib/data/     base SQLite, imports, archive Strava, sauvegarde .sillage, Garmin, circuits
lib/record/   GPS et enregistrement en service de premier plan
lib/ui/       écrans, thème, textes en français (ARB)
android/      projet Android, pont Kotlin vers Garmin Connect
test/         tests et fichiers d'essai
tool/         génération des fichiers d'essai, rejeu GPS, icône
docs/         cadrage, architecture, décisions (docs/decisions/), essai complet et relecture
```

Développée avec Claude Code : un agent chef de projet, des sous-agents développeurs et un relecteur indépendant.

## Technologies

Flutter, Dart, SQLite (`sqflite`), `geolocator`, `flutter_map` + OpenStreetMap, `flutter_secure_storage`
(Keystore Android), BRouter, API personnelle Garmin Connect, Kotlin.

## Licences des ressources

- Police Space Grotesk : SIL Open Font License 1.1 ([assets/fonts/OFL.txt](assets/fonts/OFL.txt)).
- Fond de carte : © contributeurs OpenStreetMap (ODbL), attribution affichée dans l'application.
- Icône : dessin original ([tool/icone/sillage.svg](tool/icone/sillage.svg)).

---

Licence : MIT (voir [LICENSE](LICENSE)).

Projet de Pierre Moreau — https://pierre-moreau-phd.github.io/CV/
