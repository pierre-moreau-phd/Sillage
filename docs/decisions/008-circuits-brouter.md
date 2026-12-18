# 008 — Circuits proposés, calculés par BRouter

18-12-2026 · acceptée (demande de Pierre : « proposer des circuits générés en fonction d'une distance et du type »)

Contexte : tracer une boucle demande le réseau des routes et chemins et un calcul d'itinéraire. Trois voies :
télécharger les chemins d'OpenStreetMap et tout calculer sur le téléphone (10 à 100 Mo par recherche à vélo, calcul à
écrire) ; un service à clé (OpenRouteService, GraphHopper) ; BRouter, libre, sans clé ni compte, avec un mode boucle,
des profils par pratique et le relief.

Décision : serveur public `brouter.de`, mode boucle (`engineMode=4`).
- Six types : Course, Trail, Vélo route, Vélo chemins, Marche, Randonnée ; profils et réglages dans `brouter_api.dart`.
- Trois boucles par recherche, dans trois directions ; « D'autres circuits » tourne de 40°. Un second essai si la
  distance s'écarte de plus de 10 % ou si plus de 30 % du circuit est repassé ; au-delà de 25 % d'écart, la boucle n'est
  pas proposée.
- À l'écran : vraie distance, D+, part de chemins (étiquettes OpenStreetMap), part parcourue deux fois (mesurée par
  Sillage). Annoncés comme des estimations.
- Le circuit choisi se dessine sous le tracé pendant la sortie et s'exporte en GPX. Pas de guidage à chaque carrefour.

Conséquences :
- Exception au « 100 % local », dite à l'écran avant l'envoi : la position de départ (arrondie à une dizaine de
  mètres), la distance et le type partent vers brouter.de, seulement quand on touche « Chercher ».
- Service bénévole : 403 après une vingtaine d'appels par minute, calcul coupé (400 « watchdog ») quand il est chargé.
  D'où un appel à la fois, 3 à 6 par recherche, un seul nouvel essai. Avant toute publication : héberger BRouter ou
  changer de service (comme pour les tuiles, décision 002).
- Essai réel (Dijon, Fontainebleau, Cluny ; 3 à 100 km) : 9 recherches sur 9 ont donné trois boucles fermées, la
  première en 0,2 à 7 s.
