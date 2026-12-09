# Sillage — règles du projet

Application Flutter (Android) qui enregistre et analyse les sorties sportives au GPS. 100 % locale.

## Avant et après

- Lire `docs/reprendre-ici.md` ; le mettre à jour en fin de session.
- Produit : `docs/cadrage.md`. Technique et contrat : `docs/architecture.md`. Suivi : `docs/plan.md`.
- Décisions : `docs/decisions/NNN-slug.md`.

## Code

- Couches et imports : `docs/architecture.md` ; `lib/domain/` est en Dart pur.
- Textes en français via ARB ; identifiants en anglais ; commentaires en français.
- Couleurs seulement dans `lib/ui/tokens.dart`. Fichiers de 300 lignes au plus.
- Pas de dépendance sans sa raison dans `docs/architecture.md`.
- « Fini » = `dart format`, `dart analyze --fatal-infos`, `flutter test` au vert.

## Produit

- Rien d'inventé à l'écran : chaque chiffre vient du GPS, d'un fichier ou d'une formule annoncée.
- Identité propre : rien de Strava (nom, couleurs, textes).
- Écrans épurés.

## Git et appareils

- Commits locaux en français, terminés par `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Push, dépôt distant et installation sur le téléphone de Pierre : son accord à chaque fois.
- Émulateur : toujours `adb -s emulator-5554`.
