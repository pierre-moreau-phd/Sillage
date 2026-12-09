# Sillage — reprendre ici

Lancé le 09-12-2026 à la demande de Pierre (« Recréer un Strava à nous, de A à Z »). Claude chef de projet,
développeurs sous-agents. Pause du 09-12, reprise le même jour : S1 et S2 relancés.

## État

- S0 fait et fusionné dans `main` : squelette, contrat du domaine en code, coquille, outils.
- S1 (domaine) et S2 (données + enregistrement) **interrompus en cours**, travail commité sur leurs branches,
  non fusionné :
  - `worktree-agent-a52e0da09f1c45194` (69de039), worktree `.claude/worktrees/agent-a52e0da09f1c45194` :
    tout `lib/domain/` codé, signatures inchangées ; mesures à la main justes (boucle 5025,0 m avec bruit ;
    segments A 216,00 s, B 252,89 s, C 288,96 s ; rien sur la boucle ni à l'envers). Reste : générer les fixtures
    TCX, FIT et archive Strava (écrivain FIT prêt dans `tool/parcours/`), écrire les tests du domaine,
    `dart format`, compléter l'architecture.
  - `worktree-agent-ac5c684797e96bb24` (2dd888a), worktree `.claude/worktrees/agent-ac5c684797e96bb24` :
    `lib/data/`, `lib/record/`, `lib/ui/record/` codés ; 38 tests de données et d'enregistrement verts avec
    doublures. Reste : 2 tests d'écran (Fin n'apparaît pas après l'appui long), adapter `test/ui/shell_test.dart`
    à `SillageApp(services:)`, raisons des dépendances `archive` et `sqflite_common_ffi`, tous les essais sur
    l'émulateur, puis le bout en bout après fusion de S1.
- À trancher à la reprise (proposé par S2) : `parseActivityFile(..., {Sport? sport})`, pour qu'un fichier de
  l'archive Strava sans type ne soit pas nettoyé avec les seuils de la marche.

## Reprise

1. Relancer un développeur sur chaque branche (dans son worktree), avec le reste à faire ci-dessus.
2. Fusionner S1, puis S2 (`git merge main` dans S2, essai de bout en bout sur l'émulateur).
3. Puis S3a et S3b en parallèle, S3c (Garmin : clé à créer par Pierre), S4, S5 (`docs/plan.md`).

Émulateur presque plein : APK de publication arm64 seulement, ne rien désinstaller.

## Où lire

`docs/cadrage.md`, `docs/architecture.md`, `docs/plan.md`, `docs/decisions/`.
