# Sillage — reprendre ici

Lancé le 09-12-2026 à la demande de Pierre (« Recréer un Strava à nous, de A à Z »). Claude chef de projet,
développeurs sous-agents dans des worktrees, relecteur indépendant.

## État (09-12)

- Fusionnés dans `main` : S0 (squelette, contrat), S1 (domaine complet), S2 (données, enregistrement, onglet
  Enregistrer essayé de bout en bout sur l'émulateur). 165 tests verts.
- En cours : S3a (Activités : liste, détail, carte, graphiques, export GPX, création de segment) et S3b
  (Progrès, records, segments, carte de chaleur, import, sauvegarde, réglages, icône), en parallèle.
- Défauts connus : D+ à 0 sur l'émulateur (`fused` fige l'altitude, à vérifier sur téléphone), icône de
  notification, tuiles OSM non vérifiées (pas d'Internet sur l'émulateur), premier point très faux → points
  suivants rejetés (domaine).

## Suite

1. Fusionner S3a et S3b, puis S3c (Garmin : Pierre crée la clé de l'API personnelle et la range au trousseau ;
   jamais dans la conversation ni le dépôt).
2. S4 : relecture indépendante + essai complet sur l'émulateur. S5 : corrections, captures, bilan.

Émulateur : `adb -s emulator-5554` ; APK de publication arm64 ; place juste : désinstaller seulement
`com.peetstudio.sillage` avant chaque installation. Rejouer un parcours : `tool/rejouer_gpx.sh`.

## Où lire

`docs/cadrage.md`, `docs/architecture.md`, `docs/plan.md`, `docs/decisions/`.
