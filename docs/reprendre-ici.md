# Sillage — reprendre ici

Lancé le 09-12-2026 à la demande de Pierre (« Recréer un Strava à nous, de A à Z »). Claude chef de projet,
développeurs sous-agents dans des worktrees, relecteur indépendant.

## État (19-12)

- **⏸ Développement arrêté le 19-12 par Pierre** : la 0.7.0 convient à son usage personnel. Ne rien relancer sans sa
  demande. Pas de vente prévue : clé Garmin réservée à ses propres données, tuiles OSM et brouter.de pour un usage
  personnel.
- **Copie de secours** : dépôt privé `pierre-moreau-phd/Sillage` (GitHub, compte perso), créé le 19-12 à sa demande.
  L'application est signée par `~/.android/debug.keystore` de ce Mac, qui n'est pas dans le dépôt : sans ce fichier,
  une nouvelle version ne s'installe qu'après désinstallation (sauvegarder les sorties avant).
- **0.7.0 (S13) finie** : nouveau design des six écrans principaux (décision 010), d'après les maquettes validées par
  Pierre le 19-12 (privées : https://claude.ai/artifact/GRmJDwUrXojdiYZVfPbgHj). 410 tests et 6 de performance.
  Essayée sur un émulateur temporaire : clair, sombre, petit écran, grands caractères, paysage, sortie simulée,
  circuits. Installée sur le Pixel 8a le 19-12 avec son accord. Base inchangée depuis la 0.6.0.
- **0.6.0 (S12) finie** : « Envoyer à la montre » ouvre le circuit dans Garmin Connect (décision 009 ; montre de
  Pierre : vívoactive 6). 397 tests. Remise du fichier essayée sur l'émulateur avec une appli réceptrice d'essai, puis
  envoi réel réussi par Pierre jusqu'à la montre. Installée sur le Pixel 8a le 18-12 avec son accord.
- **0.5.0 (S9 à S11) finie** : onglets Activités, Enregistrer, Progrès ; Réglages depuis chaque onglet ; circuits
  proposés (décision 008) ; statistiques en liste. 396 tests. Installée sur le Pixel 8a le 18-12 avec son accord.
- **0.4.0 (S8) finie** : dénivelé de Garmin Connect (décision 007), 376 tests. Installée sur le Pixel 8a le
  18-12 avec son accord ; les sorties déjà là se complètent à la synchro.
- **0.3.0 (S7) finie** : distance de la montre, import de tout l'historique Garmin (décision 006), après
  0.2.0 (S6 : statistiques détaillées, tracé coloré, Bilan, Tendances ; décision 005). 372 tests.
  Installée sur le Pixel 8a le 18-12 avec son accord ; à Pierre de toucher Réglages › Garmin ›
  « Importer tout l'historique » (2 min, 106 sorties).
- **V1 finie** : lots S0 à S5b fusionnés dans `main`, 323 tests verts. Bilan : `docs/bilan.md` (critères 1 à 8
  tenus ; 9 : émulateur fait, Pixel en attente de l'accord de Pierre). Captures : `docs/captures/`.
- Rapports : `docs/relecture-s4.md`, `docs/essai-s4.md`. Décisions : 001 à 004.
- Clé Garmin de Pierre au trousseau du Mac, service `sillage-garmin` (jamais affichée ; saisie dans
  l'émulateur par `adb shell input text "$(security find-generic-password -s sillage-garmin -w)"`).

Clé Garmin saisie sur le Pixel par Pierre le 18-12 ; sa course du 16-12 est arrivée. Pour la ressaisir :
Réglages › Garmin, champ touché, puis
`adb -s <pixel> shell input text "$(security find-generic-password -s sillage-garmin -w)"` (avec son accord).

À reprendre dans la doc : `docs/architecture.md` empile des sections par lot.

## Suite (seulement si Pierre relance)

1. Sur le Pixel 8a : 0.7.0 depuis le 19-12. Toute nouvelle installation : accord de Pierre. Retour de
   Pierre sur les nouveaux écrans. Sortie réelle avec Sillage et la montre en même temps
   (distance, durée, D+ ; l'émulateur fige l'altitude).
2. Importer la vraie archive Strava de Pierre (format des dates et en-têtes à confirmer).
3. Limites et mineurs laissés : `docs/bilan.md`, `docs/plan.md`.

Émulateur : `adb -s emulator-5554` ; APK de publication arm64 ; place juste (moins de 400 Mo libres) :
`adb -s emulator-5554 shell pm uninstall -k com.peetstudio.sillage` (garde les données) puis `adb install` ;
si « INSUFFICIENT_STORAGE », baisser le seuil le temps de l'installation
(`settings put global sys_storage_threshold_percentage 2`, puis `settings delete global sys_storage_threshold_percentage`). Rejouer un parcours : `tool/rejouer_gpx.sh`.
Internet sur l'émulateur : le lancer avec `-dns-server 8.8.8.8,1.1.1.1`.

## Où lire

`docs/cadrage.md`, `docs/architecture.md`, `docs/plan.md`, `docs/decisions/`.
