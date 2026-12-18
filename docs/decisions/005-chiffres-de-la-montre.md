# 005 — Chiffres de la montre et analyse détaillée

18-12-2026 · acceptée

Contexte : Pierre trouve que l'application manque de statistiques et en veut « un maximum », dans l'esprit de
Strava, avec le tracé coloré selon la vitesse. Le cadrage écartait calories et scores (« rien d'inventé »), or le
FIT de sa montre les contient, avec cadence, puissance, foulée, zones cardio et charge : Sillage les jetait.

Décision :
- Les chiffres calculés par la montre sont affichés tels quels et annoncés comme tels (bloc « D'après la montre »,
  « Zones réglées sur ta montre »). Sillage n'en calcule aucun lui-même : pas de calories ni de score maison.
- Ce que Sillage calcule a sa formule à l'écran : allure à plat (Minetti 2002), dérive cardiaque (vitesse ÷
  cardio, 2e moitié contre 1re), mètres par battement, comparaison à 10 % près de la distance.
- Tracé coloré : échelle propre à chaque sortie, du 5e au 95e centile du temps de déplacement, écartée d'au moins
  10 % de la vitesse médiane (une sortie régulière ne doit pas colorer le bruit du GPS). Bornes en légende.
- Un bloc sans donnée n'apparaît pas. Le détail reste replié (écrans épurés).

Conséquences :
- L'analyse (`computeInsights`) est calculée à l'affichage, jamais rangée : une formule corrigée vaut aussitôt
  pour toutes les sorties.
- Les sorties Garmin rangées avant le 18-12 sont retéléchargées une fois, à la synchro, pour y prendre ces
  chiffres ; identifiant, nom, sport et pause automatique sont gardés.
- Distance : la montre compte les mètres courus avant le signal GPS, Sillage non (16-12 : 5,01 contre 4,83 km,
  83 s sans position). Les deux sont affichées ; aligner Sillage sur la montre reste à décider.
