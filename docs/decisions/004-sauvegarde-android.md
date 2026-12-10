# 004 — Pas de sauvegarde Android dans le nuage

10-12-2026 · acceptée

Contexte : par défaut, Android copie les données des applications dans le compte Google (sauvegarde automatique)
et lors d'un transfert vers un nouveau téléphone. La relecture S4 (2.2) a relevé que seul le journal en était exclu :
la base et les tracés partaient donc dans le nuage, contre le choix « 100 % local » (décision 001).

Décision : la sauvegarde dans le nuage exclut tout (base, tracés, journal, coffre). Le transfert direct d'appareil à
appareil reste permis pour la base et les tracés, jamais pour le coffre (la clé Garmin se ressaisit). La sauvegarde
de l'utilisateur, c'est le fichier `.sillage`, qu'il range où il veut.

Conséquence : réinstaller Sillage sans transfert d'appareil ni fichier `.sillage` repart de zéro, ce que l'écran
Sauvegarde doit dire.
