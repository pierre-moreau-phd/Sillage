# Sillage — reprendre ici

Lancé le 09-12-2026 à la demande de Pierre (« Recréer un Strava à nous, de A à Z »). Claude chef de projet,
développeurs sous-agents.

## État

- S0 fait : squelette Flutter, contrat du domaine en code (`lib/domain/`, corps à écrire par S1), coquille à trois
  onglets, sorties GPX de test (`test/fixtures/`), `tool/parcours.dart`, `tool/rejouer_gpx.sh`.
- Prochain : S1 (domaine) et S2 (données + enregistrement) en parallèle.
- Attention : l'émulateur n'a plus que ~320 Mo libres ; l'APK de débogage (150 Mo) ne s'installe pas. Installer
  l'APK de publication arm64 (`flutter build apk --release --target-platform android-arm64`, 16 Mo) ou faire
  de la place (décision de Pierre).
- Dépôt local seulement.

## Où lire

`docs/cadrage.md`, `docs/architecture.md`, `docs/plan.md`, `docs/decisions/`.
