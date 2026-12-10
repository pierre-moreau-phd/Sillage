import 'package:flutter/material.dart';

/// Couleurs de l'identité Sillage, et seulement ici.
///
/// Blanc cassé, encre bleu nuit, vert d'eau profond ; tracé magenta, lisible sur la carte OSM.
/// Thème sombre : même idée, de nuit. Lecture dans un écran : `SillageColors.of(context)`.
@immutable
class SillageColors extends ThemeExtension<SillageColors> {
  /// Crée une palette.
  const SillageColors({
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.track,
    required this.alert,
  });

  /// Palette claire.
  static const light = SillageColors(
    background: Color(0xFFF7F8F6),
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF13212A),
    muted: Color(0xFF56656D),
    line: Color(0xFFDDE3E0),
    primary: Color(0xFF0E7C74),
    onPrimary: Color(0xFFFFFFFF),
    primarySoft: Color(0xFFD5EBE8),
    track: Color(0xFFC2185B),
    alert: Color(0xFFB3261E),
  );

  /// Palette sombre.
  static const dark = SillageColors(
    background: Color(0xFF0E1519),
    surface: Color(0xFF16222A),
    ink: Color(0xFFE3EAE7),
    muted: Color(0xFF97A6AC),
    line: Color(0xFF26343C),
    primary: Color(0xFF4FB8AD),
    onPrimary: Color(0xFF00211E),
    primarySoft: Color(0xFF173B39),
    track: Color(0xFFF06292),
    alert: Color(0xFFF2B8B5),
  );

  /// Fond des écrans.
  final Color background;

  /// Fond des cartes, de la barre du bas et des feuilles.
  final Color surface;

  /// Texte principal.
  final Color ink;

  /// Texte secondaire (contraste ≥ 4,5:1 sur [background]).
  final Color muted;

  /// Bordures et séparateurs.
  final Color line;

  /// Couleur principale : actions, onglet actif.
  final Color primary;

  /// Texte et icônes sur [primary].
  final Color onPrimary;

  /// Fond doux de la couleur principale (indicateur d'onglet, puces).
  final Color primarySoft;

  /// Tracé sur la carte et courbes.
  final Color track;

  /// Alerte, suppression, erreur.
  final Color alert;

  /// Palette du thème courant.
  static SillageColors of(BuildContext context) => Theme.of(context).extension<SillageColors>()!;

  @override
  SillageColors copyWith({
    Color? background,
    Color? surface,
    Color? ink,
    Color? muted,
    Color? line,
    Color? primary,
    Color? onPrimary,
    Color? primarySoft,
    Color? track,
    Color? alert,
  }) => SillageColors(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    line: line ?? this.line,
    primary: primary ?? this.primary,
    onPrimary: onPrimary ?? this.onPrimary,
    primarySoft: primarySoft ?? this.primarySoft,
    track: track ?? this.track,
    alert: alert ?? this.alert,
  );

  @override
  SillageColors lerp(SillageColors? other, double t) {
    if (other == null) return this;
    return SillageColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      line: Color.lerp(line, other.line, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      track: Color.lerp(track, other.track, t)!,
      alert: Color.lerp(alert, other.alert, t)!,
    );
  }
}

/// Tailles : marges, rayons, corps des chiffres.
abstract final class SillageSizes {
  /// Marge des écrans.
  static const double page = 20;

  /// Petit écart entre éléments.
  static const double gap = 8;

  /// Grand écart entre blocs.
  static const double gapLarge = 24;

  /// Rayon des cartes et boutons.
  static const double radius = 14;

  /// Icône d'un écran vide.
  static const double emptyIcon = 48;

  /// Gros chiffres pendant l'enregistrement (chrono, distance).
  static const double figureLarge = 64;

  /// Chiffres clés ailleurs.
  static const double figure = 28;

  /// Petits chiffres (totaux de la semaine, en tête de la liste des activités).
  static const double figureSmall = 20;

  /// Diamètre de la pastille du sport dans la liste des activités.
  static const double sportBadge = 40;

  /// Hauteur de la carte du tracé dans le détail d'une activité.
  static const double detailMap = 240;

  /// Hauteur d'une courbe (profil d'altitude, allure ou vitesse).
  static const double chart = 120;

  /// Épaisseur de la ligne d'une courbe.
  static const double chartLine = 2;

  /// Largeur minimale des graduations d'une courbe (« 12:34 /km », « 32,5 km/h », « 1 234 m ») :
  /// les courbes empilées s'alignent.
  static const double chartLabelWidth = 56;

  /// Hauteur d'une barre du tableau des kilomètres.
  static const double splitBar = 8;

  /// Rayon des marques de début et de fin sur la carte du tracé.
  static const double endpointDot = 6;

  /// Épaisseur du tracé sur la carte.
  static const double trackWidth = 4;

  /// Chiffres secondaires pendant l'enregistrement (distance, allure, dénivelé).
  static const double figureMedium = 34;

  /// Diamètre du bouton Départ.
  static const double startButton = 168;

  /// Hauteur des boutons Pause et Terminer (gros, faciles à toucher en courant).
  static const double controlHeight = 64;

  /// Rayon du point de position sur la carte.
  static const double positionDot = 7;

  /// Bord clair autour du point de position.
  static const double positionDotBorder = 2;

  /// Chrono pendant l'enregistrement (le plus gros chiffre de l'application).
  static const double chrono = 88;

  /// Hauteur réservée à l'indicateur d'état (pause, GPS) au-dessus du chrono.
  static const double statusHeight = 40;

  /// Icône d'une puce.
  static const double chipIcon = 18;

  /// Zoom de la mini-carte pendant l'enregistrement.
  static const double liveMapZoom = 16;

  // Progrès, segments, carte de chaleur (S3b).

  /// Hauteur du graphique des semaines.
  static const double chartHeight = 140;

  /// Rayon du haut des barres du graphique.
  static const double barRadius = 4;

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

  /// Zoom maximal de la carte d'un segment.
  static const double segmentMapMaxZoom = 17;

  /// Zoom minimal de la carte de chaleur.
  static const double heatMinZoom = 2;
}

/// Opacités appliquées aux couleurs du thème dans les graphiques (S3b).
abstract final class SillageOpacity {
  /// Remplissage sous une courbe de profil.
  static const double chartFill = 0.12;

  /// Barres des semaines non choisies (couleur principale).
  static const double bar = 0.35;

  /// Case de chaleur la plus pâle (couleur du tracé) ; la plus dense est opaque.
  static const double heatMin = 0.3;
}

/// Police de l'application (fichier variable, licence OFL : `assets/fonts/OFL.txt`).
const String sillageFont = 'SpaceGrotesk';

/// Style des chiffres (chrono, mesures) : chiffres tabulaires, qui ne dansent pas.
const TextStyle figureStyle = TextStyle(
  fontFamily: sillageFont,
  fontFeatures: [FontFeature.tabularFigures()],
  fontWeight: FontWeight.w600,
  height: 1.1,
);

/// Thème clair ou sombre de Sillage.
ThemeData sillageTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? SillageColors.dark : SillageColors.light;
  final scheme = ColorScheme.fromSeed(seedColor: c.primary, brightness: brightness).copyWith(
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondaryContainer: c.primarySoft,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    outline: c.line,
    outlineVariant: c.line,
    error: c.alert,
  );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: sillageFont,
    scaffoldBackgroundColor: c.background,
    extensions: [c],
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.primarySoft,
      surfaceTintColor: c.surface,
      elevation: 0,
    ),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
  );
}
