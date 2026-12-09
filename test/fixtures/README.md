# Sorties d'essai (générées)

Fichiers produits par `dart run tool/parcours.dart` : ne pas les modifier à la main,
relancer l'outil (déterministe, graine fixe 20261209 : mêmes octets à chaque fois).

## Méthode

- Lieu : bois de Vincennes (Paris 12e). Tracés dessinés en mètres dans un plan local
  d'origine 48.8340 N, 2.4400 E, puis convertis en degrés : formes géométriques, pas
  les vrais chemins du bois.
- Un point par seconde, horodatages UTC entiers. Altitude synthétique (40 à 64 m),
  fonction de la seule position : deux passages au même endroit ont la même altitude.
- Bruit GPS déterministe : processus AR(1) par axe, écart type 1,5 m, corrélation 0,98
  d'une seconde à l'autre (dérive lente, comme un vrai récepteur) ; altitude : AR(1)
  de 0,8 m. Coordonnées arrondies à 7 décimales, altitude à 0,1 m.
- Distances : haversine, rayon 6 371 008,8 m (le même que `lib/domain/geo.dart`).
  « Sans bruit » = somme sur les points exacts (non écrits dans le fichier) : c'est la
  **distance de référence**. « Avec bruit » = somme sur les points du fichier.
- Pas de précision (`accuracy`) ni de fréquence cardiaque dans ces GPX.

## Distances de référence

Nombres avec un point décimal, pour les copier dans les tests. Mouvement théorique =
durée − arrêts.

| Fichier | `type` | Départ (UTC) | Points | Durée | Arrêts | Mouvement | Tracé (plan, m) | **Sans bruit (m)** | Avec bruit (m) | D+ sans bruit brut / 3 m | D+ avec bruit 3 m |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `course_boucle_5km.gpx` | running (run) | 2026-11-02T07:30:00.000Z | 1538 | 25:37 | 20 s | 25:17 | 5000.0 | **5000.0** | 5025.0 | 20.9 / 15.1 | 15.3 |
| `velo_aller_retour_20km.gpx` | cycling (ride) | 2026-11-04T13:00:00.000Z | 2923 | 48:42 | 60 s | 47:42 | 20000.0 | **19994.2** | 20030.2 | 89.6 / 45.7 | 52.1 |
| `course_portion_a.gpx` | running (run) | 2026-11-07T08:00:00.000Z | 710 | 11:49 | 0 s | 11:49 | 2622.2 | **2621.8** | 2635.5 | 12.4 / 6.1 | 6.1 |
| `course_portion_b.gpx` | running (run) | 2026-11-14T08:00:00.000Z | 926 | 15:25 | 0 s | 15:25 | 2940.6 | **2940.2** | 2958.2 | 19.9 / 15.1 | 18.2 |
| `course_portion_c.gpx` | running (run) | 2026-11-21T08:00:00.000Z | 933 | 15:32 | 0 s | 15:32 | 2586.9 | **2585.7** | 2603.5 | 9.2 / 6.0 | 9.0 |
| `emulateur_1km.gpx` | running (run) | 2026-12-01T09:00:00.000Z | 331 | 5:30 | 0 s | 5:30 | 1000.0 | **1000.0** | 1009.7 | 5.4 / 3.0 | 3.4 |

Le surplus « avec bruit » vient de la dérive GPS (et des arrêts, où le bruit fait
bouger le point sur place).

## Remarques

- `course_boucle_5km.gpx` : Boucle du bois. Boucle fermée ; un arrêt de 20 s vers 2,6 km (pause automatique).
- `velo_aller_retour_20km.gpx` : Aller-retour à vélo. 10 km aller, demi-tour avec arrêt de 60 s, 10 km retour sur le même tracé.
- `course_portion_a.gpx` : Course A — portion commune. Portion commune à allure constante 4:30/km.
- `course_portion_b.gpx` : Course B — portion commune. Portion commune à allure constante 5:15/km.
- `course_portion_c.gpx` : Course C — portion commune. Portion commune à allure constante 6:00/km.
- `emulateur_1km.gpx` : Parcours émulateur. Pour `tool/rejouer_gpx.sh` : 500 m vers l'est puis 500 m vers le nord, 5:30/km.

## Portion commune (segments)

Les trois courses `course_portion_*.gpx` arrivent chacune par un autre chemin,
suivent la même portion d'ouest en est, puis repartent ailleurs. Arc légèrement
courbé (flèche de 60 m).

- Départ : 48.8371476, 2.4304363
- Arrivée : 48.8371476, 2.4412140
- Longueur : 800.0 m dans le plan, 799.95 m en haversine

Allure constante de 50 m avant à 50 m après la portion : le temps théorique est exact.

| Fichier | Allure | Entrée (s après le départ) | Sortie (s) | **Temps (s)** |
| --- | ---: | ---: | ---: | ---: |
| `course_portion_a.gpx` | 4:30/km | 269.82 | 485.82 | **216.00** |
| `course_portion_b.gpx` | 5:15/km | 345.87 | 597.87 | **252.00** |
| `course_portion_c.gpx` | 6:00/km | 349.51 | 637.51 | **288.00** |

## FIT, TCX et archive Strava

Générés par le même outil, à partir des mêmes points bruités que les GPX (positions FIT en
semicercles : écart de 5 mm au plus ; altitude FIT au 0,2 m). Fréquence cardiaque
synthétique (`syntheticHr` dans `tool/parcours/fit_fixtures.dart`, de 118 à 150 environ).
Écrivain FIT : `tool/parcours/fit_writer.dart` (protocole officiel, sans code tiers).

| Fichier | Contenu | Attendu à la lecture |
| --- | --- | --- |
| `course_portion_b.fit` | Course B. Petit-boutiste, en-tête de 14 octets, CRC. `file_id` ; `developer_data_id` + `field_description` + champ développeur (puissance) sur les `record` ; types locaux redéfinis (0 : `file_id` puis `record`) ; un `record` sur dix à horodatage compressé (type local 3) ; deux `record` sans position avant le signal ; cardio invalide (0xFF) une fois sur 97 ; `enhanced_altitude`, `enhanced_speed` ; `event` start et stop_all ; tour, séance (running), activité. | run, 926 points (ceux du GPX B), même distance que le GPX B à 0,1 m près, segment de la portion retrouvé. |
| `velo_aller_retour_20km.fit` | Vélo aller-retour. **Gros-boutiste**, en-tête de **12 octets**. Message `sport` (cycling / road) ; `altitude` et `speed` simples ; arrêt de 60 s au demi-tour enregistré comme une montre : `event` stop_all, aucun `record` pendant l'arrêt, `event` start. | ride, 2864 points, une pause de 60 s, mouvement 47:42. |
| `tapis_sans_gps.fit` | Course sur tapis (running / treadmill) : `record` avec distance, vitesse et cardio, sans position. | Refusé : `FormatException` (pas de tracé). |
| `course_boucle_5km.tcx` | Boucle du bois. `Activity Sport="Running"`, un `Lap` par km, cardio, vitesse en extension `ns3:TPX`, un premier `Trackpoint` sans position, nom dans `Notes`. | run, « Boucle du bois », mêmes points que le GPX boucle. |

### `archive_strava/` (faux extrait d'archive de compte)

`activities.csv` à la manière de l'export réel : colonnes repérées par leur nom, `Elapsed
Time` et `Distance` en double, dates au format anglais (`Nov 2, 2026, 7:30:00 AM`, UTC),
champs entre guillemets avec virgule, guillemets doublés et retour à la ligne.

| Activity ID | Nom | Type | Fichier |
| --- | --- | --- | --- |
| 12000000001 | Footing émulateur | Run | `activities/12000000001.gpx` (le GPX émulateur) |
| 12000000002 | Boucle du bois | Run | `activities/12000000002.tcx.gz` (le TCX ci-dessus) |
| 12000000003 | Sortie "longue", aller-retour | Ride | `activities/12000000003.fit.gz` (le FIT vélo) |
| 12000000004 | Marche (saisie à la main) | Walk | aucun : ligne omise à la lecture |
| 12000000005 | Début de sortie vélo | Ride | `activities/12000000005.gpx` : 300 premiers points du vélo, **sans `type`** (lu comme marche, le plafond de 5 m/s le viderait : il faut passer `sport: Sport.ride`) |
