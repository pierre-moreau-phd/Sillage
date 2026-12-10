# Sillage

Application Android (Flutter) qui enregistre et analyse les sorties sportives au GPS, 100 % locale : enregistrement,
activités, records, segments, carte de chaleur, import GPX/TCX/FIT et archive Strava, sorties de la montre Garmin
(API personnelle officielle), sauvegarde dans un fichier `.sillage`.

État : V1 finie le 10-12-2026, installée sur le Pixel de Pierre. Bilan : [docs/bilan.md](docs/bilan.md).

## Lire

- [docs/reprendre-ici.md](docs/reprendre-ici.md) : où on en est, quoi faire ensuite.
- [docs/cadrage.md](docs/cadrage.md) : produit, périmètre, critères de réussite.
- [docs/architecture.md](docs/architecture.md) : couches, contrat du domaine, données, interface.
- [docs/plan.md](docs/plan.md) : lots et journal. [docs/decisions/](docs/decisions/) : décisions 001 à 004.
- [docs/relecture-s4.md](docs/relecture-s4.md), [docs/essai-s4.md](docs/essai-s4.md) : relecture et essai complet.
- [docs/captures/](docs/captures/) : un écran par capture (données d'essai).

## Construire

```sh
flutter pub get
dart format lib test tool && dart analyze --fatal-infos && flutter test
flutter build apk --release --target-platform android-arm64
```

Essais sur l'émulateur et rejeu d'un parcours GPS : voir `docs/reprendre-ici.md` et `tool/rejouer_gpx.sh`.
