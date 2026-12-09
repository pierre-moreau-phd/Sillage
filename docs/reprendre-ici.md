# Sillage — reprendre ici

Lancé le 09-12-2026 à la demande de Pierre (« Recréer un Strava à nous, de A à Z »). Claude chef de projet,
développeurs sous-agents dans des worktrees, relecteur indépendant.

## État (09-12)

- Fusionnés dans `main` : S0, S1 (domaine), S2 (enregistrement), S3a (Activités), S3b (Progrès, records,
  segments, chaleur, import, sauvegarde, réglages, icônes). 207 tests verts. Critères 1, 2, 3, 5, 6 mesurés.
- En cours : S3c (Garmin par l'API personnelle + import par partage Android). Essai réel : il faut que Pierre
  crée sa clé et la range au trousseau sous le service `sillage-garmin` (jamais dans la conversation).
- À corriger en S5 : allure « 0:00 /km » pour 0 km (écran de fin), courbe d'allure bruitée, axes des courbes,
  marge du critère 5 (course C à 0,04 s : interpoler les extrémités des segments ?), D+ à vérifier sur téléphone.

## Suite

1. Fusionner S3c ; essai réel Garmin dès que la clé est au trousseau.
2. S4 : relecture indépendante + essai complet sur l'émulateur. S5 : corrections, captures, bilan.

Émulateur : `adb -s emulator-5554` ; APK de publication arm64 ; place juste : désinstaller seulement
`com.peetstudio.sillage` avant chaque installation. Rejouer un parcours : `tool/rejouer_gpx.sh`.
Internet sur l'émulateur : le lancer avec `-dns-server 8.8.8.8,1.1.1.1`.

## Où lire

`docs/cadrage.md`, `docs/architecture.md`, `docs/plan.md`, `docs/decisions/`.
