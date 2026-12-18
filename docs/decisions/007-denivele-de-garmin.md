# 007 — Dénivelé de Garmin

18-12-2026 · acceptée (choix de Pierre : « comme la distance »)

Contexte : il y a deux dénivelés chez Garmin. Celui du fichier FIT (`total_ascent`), brut, vaut souvent le double
(16-12 : 66 m) ; celui du résumé Garmin Connect (`elevationGain`), corrigé par Garmin, vaut 32 m. La question avait
été posée à Pierre avec le premier ; Sillage calculait 25 m.

Décision :
- Une sortie Garmin prend le D+ et le D− du résumé Garmin Connect. Le chiffre brut du fichier n'est pas lu.
- Étiquette « D+ (Garmin) » dans le détail, « D+ (GPS) » pour les autres sorties ; « D+ » tout court dans les
  totaux, qui mélangent les deux.
- Courbe d'altitude, dénivelé par kilomètre et allure à plat restent tirés de l'altitude du tracé.

Conséquences : `watchReaderVersion` 3. Les sorties déjà rangées se complètent à la synchro d'après la liste, sans
retélécharger leurs fichiers (107 sorties en 1,7 s, mêmes statistiques qu'un import neuf). Sur 74 courses, écart moyen
de 15 m avec l'ancien calcul de Sillage (total : 3 939 m chez Garmin, 4 244 chez Sillage).
