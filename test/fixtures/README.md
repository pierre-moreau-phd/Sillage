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
