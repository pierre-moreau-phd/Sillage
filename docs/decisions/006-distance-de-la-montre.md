# 006 — Distance de la montre et historique Garmin

18-12-2026 · acceptée (choix de Pierre)

Contexte : le 16-12, la montre compte 5,01 km et Sillage 4,83 : les 83 premières secondes n'ont pas de position.
Le 5 km ne comptait donc pas dans les records. Et la synchro ne remontait qu'à 30 jours : Tendances et Bilan vides.

Décision :
- Une sortie FIT dont chaque point a une distance (champ `distance` des `record`, jamais décroissante) est mesurée
  par la montre : distance, allure, kilomètres, meilleurs temps. Sinon, distance du GPS, comme avant.
- Les mètres et secondes d'avant le premier point GPS comptent (`odometer` du premier point, `leadSeconds`). Ils ne
  sont pas dessinés sur la carte ; l'écran le dit (« Avant le signal GPS »). Attente sans bouger : temps d'arrêt.
- À l'arrivée du signal, la montre rattrape parfois son retard d'un bond (76 m en 4 s) : ces premiers points
  (10 s au plus) sont rendus au départ, sinon ils feraient un faux record.
- Historique : import demandé par un geste (Réglages › Garmin), du plus récent au plus ancien, sans curseur : ce
  qui manque est recalculé à chaque fois, donc une coupure se reprend.

Vérifié sur les 107 sorties GPS de Pierre (27-10-2025 au 16-12-2026) : écart maximal de 3,3 m avec le résumé de
Garmin Connect, aucune sans distance. Import réel : 106 sorties en 108 s, sans refus ; une seconde fois : rien.

Limites : pas de cadence connue de l'API (429 sans délai vers 100 téléchargements par minute : un par seconde ici) ;
les segments gardent leur longueur GPS ; les sorties enregistrées par le téléphone restent mesurées au GPS.
- le dénivelé reste calculé par Sillage (hystérésis de 3 m) : sur 74 courses, 28 m d'écart moyen avec Garmin, qui
  compte plus (16-12 : 25 m contre 66). À trancher si Pierre le remarque.
