# 009 — Circuit envoyé à la montre par Garmin Connect

18-12-2026 · acceptée (demande de Pierre : « envoyer le circuit sur la montre »)

Contexte : la montre de Pierre (vívoactive 6, lue dans le FIT de sa dernière sortie) sait suivre un parcours reçu de
Garmin Connect. L'API personnelle (décision 003) est en lecture seule : elle ne peut pas y déposer un parcours ; l'API
Courses de Garmin est réservée aux entreprises. Le partage ordinaire d'Android ne mène pas à Garmin Connect : la
version 5.31.1 n'accepte un GPX que par « Ouvrir avec » (`ACTION_VIEW`, type `application/gpx+xml`).

Décision : bouton « Envoyer à la montre » sur l'écran des circuits. Sillage écrit le GPX, puis l'ouvre directement dans
Garmin Connect (`GarminConnect.kt`), qui en fait un parcours. Pierre l'enregistre, puis l'envoie à la montre depuis
Garmin Connect. Aucun accès non officiel.

Conséquences :
- Deux gestes restent dans Garmin Connect : enregistrer le parcours, l'envoyer à l'appareil. Sillage ne peut pas les
  faire à sa place ni savoir s'ils sont faits.
- Le circuit part alors chez Garmin, dans le compte de Pierre.
- Garmin Connect ne lit que le fichier ouvert : fournisseur de fichiers à part, limité à `cache/export`.
- Sans Garmin Connect sur le téléphone, un message le dit.
- Si Garmin ferme cette porte : partage du GPX, puis import sur le site Garmin Connect.

Sur la montre (manuel vívoactive 6, p. 71) : activité GPS, défiler, Navigation › Parcours, choisir, puis suivre.
