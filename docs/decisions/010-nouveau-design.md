# 010 — Nouveau design : la carte et les chiffres d'abord

19-12-2026 · acceptée (maquettes validées par Pierre : « go fais les proposés »)

Contexte : les écrans de la 0.6.0 empilaient des blocs de même poids ; la carte, l'élément le plus parlant d'une
sortie, y était petite, et l'écran Enregistrer presque vide. Maquettes avant / après de six écrans, privées :
https://claude.ai/artifact/GRmJDwUrXojdiYZVfPbgHj

Décision : mêmes données, même identité (Space Grotesk, mêmes couleurs), nouvelle hiérarchie.
- Carte pleine largeur sur Enregistrer, Pendant, Circuits et Détail, avec un panneau dessous ; fond OSM adouci.
- Un ou deux grands chiffres par écran, le reste en petit, aligné à gauche.
- Pendant la sortie : panneau sombre dans les deux thèmes, chrono de 104, pas de barre d'onglets.
- Chaque sortie de la liste se reconnaît à la forme de son tracé.
- Dans Progrès, chaque entrée du menu montre déjà son chiffre.
- Détail : records et meilleurs temps réunis ; kilomètres en barres autour de l'allure moyenne ; courbes sur un même axe.

Conséquences :
- Courbe d'allure lissée sur 60 s au lieu de 30, annoncé sous les courbes. L'allure la plus rapide reste sur 30 s.
- Kilomètres : la barre montre l'écart à la moyenne, plus l'allure elle-même, qui est écrite à côté.
- Les statistiques restent toutes visibles en liste (demande de Pierre du 18-12).
- Bilan affiche les km d'un seul sport quand le filtre est sur « Tous » ; son icône le dit. La maquette additionnait
  course et vélo, ce qui ne veut pas dire grand-chose.
