# 001 — Flutter Android, 100 % local

09-12-2026 · acceptée

Contexte : enregistrer une sortie écran éteint demande une vraie application ; une page web publiée ne peut pas
lire la position. Les autres applications de Pierre sont en Flutter.

Décision : Flutter, Android d'abord, données sur le téléphone seulement (SQLite + fichiers), sans compte ni
serveur. Strava : seulement par son archive de compte (formats ouverts), jamais par son API ni rétro-ingénierie.

Conséquences : pas de social ni de synchronisation ; sauvegarde par fichier.
