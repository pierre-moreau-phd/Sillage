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
  Levées en partie par S3c : voir ci-dessous.
- Si l'offre disparaît, repli : import manuel d'un FIT (partage Android vers Sillage, ou export depuis le site
  Garmin Connect).

## Vérifié par S3c (09-12-2026)

Sources : la spécification OpenAPI « Garmin Connect Personal API 1.0.0 » intégrée à
developer.garmin.com/gc-developer-program/personal/swagger-docs/ ; la FAQ et la page personal-api ; le dépôt
github.com/garmin/connect-personal-api-python (`constants.py`, `auth.py`, `client.py`, README) ; un essai réel
avec la clé de Pierre sur l'émulateur (APK de publication).

- **Confirmé** — échange : `POST https://personal.connectapi.garmin.com/personalapitoken-service/personal-api/personal-api-key/token`,
  en-tête `Authorization: ApiKey <clé>`. Réponse : un JWT en texte brut, valable 24 h (`exp`), sans jeton de
  rafraîchissement. Clé de Pierre acceptée au premier essai. L'exemple officiel réutilise un jeton tant qu'il lui
  reste plus d'une heure et ne réessaie pas un 401. Sillage fait de même, mais tente un nouvel échange puis un
  seul nouvel essai.
- **Confirmé** — liste : `GET /activitylist-service/activities/search/activities`. Pagination par décalage :
  `start` et `limit` (99 par défaut). Tri : `sortOrder` (`desc` par défaut). Filtres de jours :
  `startDate`/`endDate` au format AAAA-MM-JJ. Réponse : un tableau de résumés (`activityId`, `activityName`,
  `startTimeGMT`, `beginTimestamp`, `activityType.typeKey`, `hasPolyline`…), vide à la fin. Sillage demande
  `sortOrder=asc`, par pages de 20.
- **Confirmé** — fichier : `GET /download-service/files/activity/{activityId}` → zip
  (`application/x-zip-compressed`) qui contient le FIT d'origine.
- **Corrigé** — l'API ne donne pas l'expiration de la clé : le jeton vit 24 h, quelle que soit la clé, et aucun
  chemin ne la renvoie. Sillage la demande à Pierre (date de la page Garmin, facultative) et prévient 14 jours
  avant.
- **Non publié** — limites de débit : ni la spécification, ni la FAQ, ni l'exemple n'en donnent. Aucun 429
  pendant l'essai. Sillage respecte `Retry-After` s'il vient, sinon attend 15 min.
- **Non mesuré** — profondeur de l'historique : Sillage ne remonte que 30 jours à la première synchro
  (l'historique passe par l'archive Strava).
- **Contenu du FIT** (essai réel, sorties de novembre 2026) :
  - Deux courses importées, chacune avec son nom Garmin (« Amiens Course à pied »), le sport, le tracé complet
    sur la carte OSM et l'altitude (D− 100 m le 14-11).
  - Cardio présent : moyenne 158 bpm, max 176 bpm le 14-11.
  - Tours : non vérifiés, Sillage ne les lit pas encore.
  - Deux séances de musculation : FIT sans aucune position. Sillage les compte « sans tracé » et ne les importe
    pas.
- Repli : le partage Android vers Sillage (FIT, GPX, TCX) et « Ouvrir avec » marchent, application ouverte ou
  fermée (S3c).
