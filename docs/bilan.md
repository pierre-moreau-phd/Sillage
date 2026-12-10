# Sillage — bilan (10-12-2026)

Demande de Pierre le 09-12 : « Recréer un Strava à nous, de A à Z ». Réalisé en deux jours par Claude chef de
projet, des développeurs sous-agents (un worktree par lot) et un relecteur indépendant. Rien n'a été poussé :
le dépôt est local.

## Ce que fait l'application (V1)

- **Enregistrer** une sortie au GPS (course, vélo, marche, rando, autre) : chrono, distance, allure ou vitesse,
  D+, mini-carte ; pause manuelle et automatique ; écran éteint et arrière-plan ; reprise après arrêt brutal.
- **Activités** : liste avec totaux de la semaine ; détail avec carte, chiffres clés, kilomètres, courbes
  d'altitude et d'allure, records battus, passages sur segments ; renommer, supprimer, exporter en GPX.
- **Progrès** : volume des 12 dernières semaines, records par distance et par sport, segments et classement de
  ses passages, carte de chaleur filtrable.
- **Garmin** : les sorties de la montre arrivent toutes seules, par l'API personnelle officielle (décision 003).
- **Import** : fichiers GPX, TCX, FIT, archive Strava, et « Partager vers Sillage » depuis une autre appli.
- **Sauvegarde** : un fichier `.sillage` à enregistrer ou partager, restauration tout ou rien. Rien ne part dans
  le nuage (décision 004).

Captures : `docs/captures/` (données d'essai, aucune sortie réelle de Pierre).

## Critères de réussite (`docs/cadrage.md`)

| # | Critère | Résultat |
| --- | --- | --- |
| 1 | Domaine en Dart pur, testé | Tenu : 323 tests, dont les distances, kilomètres, D+, pause auto, records, segments, GPX/TCX/FIT. |
| 2 | Enregistrement à moins de 2 % | Tenu sur l'émulateur, parcours de 1 km rejoué à vitesse réelle : 1,00 à 1,02 km écran allumé, éteint, en arrière-plan. Arrêt brutal : sortie gardée et reprise. |
| 3 | Archive Strava entière | Tenu sur l'échantillon : 3 sorties, noms et sports justes, 1 doublon écarté. |
| 4 | Sortie de la montre Garmin | Tenu avec la vraie clé de Pierre : 2 courses avec tracé, cardio et altitude. |
| 5 | Segments à 1 s près | Tenu contre le temps vrai entre les extrémités (écart ≤ 0,4 s). Contre la théorie, 11 cas sur 12 sous 1 s, pire 1,08 s : c'est le bruit du GPS aux extrémités (environ 1 s), pas le calcul. |
| 6 | 1 000 activités | Tenu : liste à 16,7 ms par image, carte de chaleur en 0,2 à 0,33 s (émulateur). |
| 7 | Format, analyse, tests au vert ; 300 lignes | Tenu (les fichiers de textes générés ne sont pas versionnés). |
| 8 | Relecture indépendante | Faite : 4 graves, 13 moyens corrigés ; l'essai complet a ajouté 4 moyens, corrigés. |
| 9 | Émulateur + captures ; Pixel avec accord | Émulateur et captures faits. **Pixel : en attente de l'accord de Pierre.** |

## Ce que la relecture a attrapé

Une restauration pendant une synchro Garmin pouvait perdre des sorties ; une sortie Garmin envoyée en retard
n'était jamais récupérée ; un premier point GPS faux ou un trou réduisait une sortie à un seul point ; un sport
inconnu devenait « marche » ; un arrêt au bout d'un segment gonflait son temps. Tous corrigés, chacun avec un test
qui reproduit le cas.

## Limites connues

- **D+ sur un vrai téléphone** : l'émulateur fige l'altitude (D+ = 0). À vérifier à la première sortie ; si
  le défaut persiste, écouter le GPS brut demande un peu de code Android.
- **Fermer Sillage depuis les applis récentes pendant une sortie** arrête l'enregistrement (Android tue le
  service). La sortie est proposée à la réouverture, mais la distance parcourue entre-temps est perdue.
- **Records** en temps écoulé, arrêts compris (annoncé à l'écran) : ils peuvent dépasser la durée de
  déplacement affichée sur la sortie.
- **Garmin** : l'API ne donne pas l'expiration de la clé (date à saisir pour être prévenu) ; débit et
  profondeur d'historique non mesurés ; première synchro sur 30 jours ; tours non lus.
- **Tuiles OpenStreetMap** : usage personnel seulement ; changer de fournisseur avant toute publication
  (décision 002).
- Archive Strava réelle pas encore essayée (format des dates et en-têtes à confirmer).
- Mineurs laissés et leur raison : `docs/plan.md` (journal du 10-12) et `docs/architecture.md`.

## Suite proposée

1. Installer sur le Pixel (accord de Pierre), faire une vraie sortie avec Sillage et la montre en même temps :
   comparer distance, durée et D+.
2. Importer la vraie archive Strava de Pierre.
3. Si l'usage tient quelques semaines : ce qui manque le plus à l'usage, pas à la liste.
