# Sillage — reprendre ici

Lancé le 09-12-2026 à la demande de Pierre (« Recréer un Strava à nous, de A à Z »). Claude chef de projet,
développeurs sous-agents dans des worktrees, relecteur indépendant.

## État (10-12)

- Fusionnés dans `main` : S0, S1 (domaine), S2 (enregistrement), S3a (Activités), S3b (Progrès, records,
  segments, chaleur, import, sauvegarde, réglages, icônes). 207 tests verts. Critères 1, 2, 3, 5, 6 mesurés.
- S3c fusionné aussi (Garmin + partage Android), 238 tests. Clé Garmin de Pierre au trousseau du Mac, service
  `sillage-garmin` (jamais affichée ; saisie dans l'émulateur par `adb shell input text "$(security …-w)"`).
- S4 fait (relecture : `docs/essai-s4.md` et rapport de relecture). S5 livré sur sa branche, à relire puis
  fusionner : corrections des deux rapports, 302 tests ; détail dans `docs/plan.md` (journal du 10-12) et
  `docs/architecture.md` (« Corrections de S5 »).
- Décisions en attente : sauvegarde Android de la base et des tracés (« 100 % locale » ?) ; fenêtre de la
  vitesse max (10 s, sensible au bruit du départ) ; textes d'erreur venus du domaine (codes traduits par l'ARB).
- D+ à vérifier sur un téléphone (l'émulateur fige l'altitude).

## Suite

1. Relire S5, fusionner dans `main`.
2. Bilan, puis installation sur le Pixel : seulement avec l'accord de Pierre.

Émulateur : `adb -s emulator-5554` ; APK de publication arm64 ; place juste (moins de 400 Mo libres) :
`adb -s emulator-5554 shell pm uninstall -k com.peetstudio.sillage` (garde les données) puis `adb install`. Rejouer un parcours : `tool/rejouer_gpx.sh`.
Internet sur l'émulateur : le lancer avec `-dns-server 8.8.8.8,1.1.1.1`.

## Où lire

`docs/cadrage.md`, `docs/architecture.md`, `docs/plan.md`, `docs/decisions/`.
