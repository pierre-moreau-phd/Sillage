# 003 — Sorties de la montre Garmin par l'API personnelle Garmin

09-12-2026 · acceptée

Contexte : Pierre enregistre ses sorties avec une montre Garmin et les envoie à Strava par Garmin Connect. Il veut
qu'elles arrivent aussi dans Sillage. Depuis le 21-10-2026, Garmin ouvre une offre « Personal » à tout titulaire
d'un compte, sans demande d'agrément : une clé personnelle (30 jours à 1 an) créée sur
connect.garmin.com/app/settings/personalApiToken, échangée contre un jeton de 24 h
(`POST https://personal.connectapi.garmin.com/personalapitoken-service/personal-api/personal-api-key/token`,
en-tête `Authorization: ApiKey …`, pas de jeton de rafraîchissement), lecture seule, activités en JSON et en FIT.
Usage personnel seulement (« not intended for commercial applications serving multiple end users »).
Sources : developer.garmin.com/gc-developer-program/personal/personal-api/ et personal-faq/ ; dépôt d'exemple
github.com/garmin/connect-personal-api-python.

Décision : Sillage récupère les nouvelles sorties Garmin à l'ouverture et sur demande (tirer pour actualiser).
La clé est saisie par Pierre dans les Réglages et rangée dans le coffre Android (jamais dans le dépôt ni dans un
journal). Le FIT est lu par le lecteur du domaine. Strava continue de recevoir les sorties par Garmin, sans lien
avec Sillage. Exclu : l'accès non officiel à Garmin Connect (identifiants, bibliothèques non officielles).

Conséquences :
- La clé expire (un an au plus) : Sillage prévient avant et explique comment la renouveler.
- Inconnues à lever avec une vraie clé : chemins exacts, profondeur de l'historique, contenu du FIT (Garmin retire
  parfois des champs comme la VO2 max ; la trace GPS, le cardio et les tours sont attendus), limites de débit.
- Si l'offre disparaît, repli : import manuel d'un FIT (partage Android vers Sillage, ou export depuis le site
  Garmin Connect).
