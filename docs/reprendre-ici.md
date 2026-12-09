# Sillage — reprendre ici

Lancé le 09-12-2026 à la demande de Pierre (« Recréer un Strava à nous, de A à Z »). Claude chef de projet,
développeurs sous-agents dans des worktrees, relecteur indépendant.

## État (09-12)

- Fusionnés dans `main` : S0, S1 (domaine), S2 (enregistrement), S3a (Activités), S3b (Progrès, records,
  segments, chaleur, import, sauvegarde, réglages, icônes). 207 tests verts. Critères 1, 2, 3, 5, 6 mesurés.
- S3c fusionné aussi (Garmin + partage Android), 238 tests. Clé Garmin de Pierre au trousseau du Mac, service
  `sillage-garmin` (jamais affichée ; saisie dans l'émulateur par `adb shell input text "$(security …-w)"`).
- En cours : S4 (relecture indépendante + essai complet sur l'émulateur).
- À corriger en S5 : allure « 0:00 /km » pour 0 km (écran de fin), courbe d'allure bruitée, axes des courbes,
  type Garmin inconnu (aujourd'hui marche par défaut), recouvrement Garmin d'un jour, marge du critère 5 (course C à 0,04 s : interpoler les extrémités des segments ?), D+ à vérifier sur téléphone.

## Suite

1. Rassembler les constats de S4 dans `docs/plan.md`, puis S5 (corrections).
2. S5 : corrections, captures, bilan. Installation sur le Pixel : seulement avec l'accord de Pierre.

Émulateur : `adb -s emulator-5554` ; APK de publication arm64 ; place juste : désinstaller seulement
`com.peetstudio.sillage` avant chaque installation. Rejouer un parcours : `tool/rejouer_gpx.sh`.
Internet sur l'émulateur : le lancer avec `-dns-server 8.8.8.8,1.1.1.1`.

## Où lire

`docs/cadrage.md`, `docs/architecture.md`, `docs/plan.md`, `docs/decisions/`.
