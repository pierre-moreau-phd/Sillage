/// Tailles et opacités de Sillage (les couleurs restent dans `tokens.dart`).
library;

/// Tailles : marges, rayons, corps des chiffres.
abstract final class SillageSizes {
  /// Marge des écrans.
  static const double page = 16;

  /// Petit écart entre éléments.
  static const double gap = 8;

  /// Grand écart entre blocs.
  static const double gapLarge = 24;

  /// Rayon des cartes et boutons.
  static const double radius = 14;

  /// Icône d'un écran vide.
  static const double emptyIcon = 48;

  /// Chiffres clés ailleurs.
  static const double figure = 28;

  /// Petits chiffres (totaux de la semaine, en tête de la liste des activités).
  static const double figureSmall = 20;

  /// Distance et durée en tête du détail ; total de la semaine dans la liste.
  static const double figureHero = 44;

  /// Distance d'une ligne de la liste, d'un circuit, chiffres secondaires du détail.
  static const double figureRow = 22;

  /// Titre d'un onglet ou d'une sortie ; titre d'un bloc.
  static const double title = 30, blockTitle = 20;

  /// Unité à côté d'un chiffre : part de son corps, et corps minimal.
  static const double unitShare = 0.42, unitMin = 13;

  /// Pastille du tracé d'une sortie dans la liste, épaisseur de son trait et point d'arrivée.
  static const double shapeTile = 52, shapeLine = 2.4, shapeDot = 3.6;

  /// Aperçu de la carte de chaleur et courbe de tendance dans le menu de Progrès.
  static const double heatPreview = 44, sparkWidth = 60, sparkHeight = 24;

  /// Carte de la dernière sortie ; carte en tête du détail ; plus petite carte au-dessus d'un
  /// panneau (en dessous, l'écran défile).
  static const double latestMap = 180, heroMap = 352, sheetMapMin = 220;

  /// Rayon d'un panneau posé sur la carte, et d'une grande carte de la liste.
  static const double sheetRadius = 26, cardRadius = 22;

  /// Bouton rond posé sur la carte.
  static const double mapButton = 48;

  /// Hauteur minimale d'une ligne de chiffres.
  static const double row = 48;

  /// Largeur de la colonne des meilleurs temps (« 1:23:45 »).
  static const double timeColumn = 64;

  /// Hauteur de la carte du tracé dans le détail d'une activité.
  static const double detailMap = 240;

  /// Hauteur d'une courbe (profil d'altitude, allure ou vitesse).
  static const double chart = 120;

  /// Épaisseur de la ligne d'une courbe.
  static const double chartLine = 2;

  /// Rayon du point d'une sortie sur une courbe de tendance.
  static const double chartDot = 3;

  /// Largeur minimale des graduations d'une courbe (« 12:34 /km », « 177 pas/min », « 1 234 m ») :
  /// les courbes empilées s'alignent.
  static const double chartLabelWidth = 72;

  /// Hauteur d'une courbe du détail.
  static const double curve = 76;

  /// Hauteur d'une barre du tableau des kilomètres et des répartitions.
  static const double splitBar = 12;

  /// Hauteur d'une ligne du tableau des kilomètres.
  static const double splitRow = 28;

  /// Rayon des marques de début et de fin sur la carte du tracé.
  static const double endpointDot = 6;

  /// Épaisseur du tracé sur la carte.
  static const double trackWidth = 4;

  /// Épaisseur du tracé coloré, et de son liseré (1 de chaque côté).
  static const double speedTrack = 5, trackCasing = 7;

  /// Épaisseur du circuit à suivre, plus large que le tracé qui le recouvre.
  static const double circuitWidth = 7;

  /// Chiffres secondaires pendant l'enregistrement (distance, allure, dénivelé).
  static const double figureMedium = 32;

  /// Diamètre du bouton Départ.
  static const double startButton = 132;

  /// Diamètre du bouton d'un sport, et son icône.
  static const double sportButton = 52, sportIcon = 26;

  /// Hauteur des boutons Pause et Terminer (gros, faciles à toucher en courant).
  static const double controlHeight = 72;

  /// Hauteur du bouton principal d'un panneau.
  static const double mainButton = 56;

  /// Rayon du point de position sur la carte.
  static const double positionDot = 8;

  /// Bord clair autour du point de position.
  static const double positionDotBorder = 2;

  /// Chrono pendant l'enregistrement (le plus gros chiffre de l'application).
  static const double chrono = 104;

  /// Icône d'une puce.
  static const double chipIcon = 18;

  /// Zoom de la mini-carte pendant l'enregistrement.
  static const double liveMapZoom = 16;

  /// Zoom de la carte des circuits avant la première proposition (quelques kilomètres).
  static const double circuitMapZoom = 13;

  // Progrès, segments, carte de chaleur (S3b).

  /// Hauteur du graphique des semaines, avec la place des valeurs au-dessus et des dates dessous.
  static const double volumeChart = 176, chartValue = 18, chartTicks = 24;

  /// Rayon du haut des barres du graphique.
  static const double barRadius = 6;

  /// Hauteur d'une barre de semaine vide (repère).
  static const double barEmpty = 2;

  /// Hauteur de la carte d'un segment.
  static const double segmentMapHeight = 200;

  /// Côté minimal d'une case de chaleur à l'écran (sinon invisible vue de loin).
  static const double heatCellMin = 1.5;

  /// Largeur de la barre de légende de la carte de chaleur.
  static const double heatLegendWidth = 96;

  /// Épaisseur de la barre de légende de la carte de chaleur.
  static const double heatLegendBar = 8;

  /// Marge autour des tracés quand la carte les cadre.
  static const double mapFitPadding = 32;

  /// Trait des repères d'un graphique (relecture S4 6.2).
  static const double chartGrid = 1;

  /// Trait d'un petit rond de chargement dans un bouton.
  static const double buttonProgress = 2;

  /// Zoom maximal de la carte d'un segment ; zoom minimal de la carte de chaleur.
  static const double segmentMapMaxZoom = 17, heatMinZoom = 2;
}

/// Opacités appliquées aux couleurs du thème dans les graphiques (S3b).
abstract final class SillageOpacity {
  /// Remplissage sous une courbe de profil.
  static const double chartFill = 0.12;

  /// Tracés superposés dans l'aperçu de la carte de chaleur.
  static const double heatPreview = 0.6;

  /// Disque de la précision du GPS autour de la position.
  static const double accuracy = 0.16;

  /// Barres des semaines non choisies (couleur principale).
  static const double bar = 0.35;

  /// Case de chaleur la plus pâle (couleur du tracé) ; la plus dense est opaque.
  static const double heatMin = 0.3;
}
