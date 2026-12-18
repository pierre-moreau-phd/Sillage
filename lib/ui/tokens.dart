import 'package:flutter/material.dart';

export 'sizes.dart';
export 'theme.dart';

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
    required this.relief,
    required this.cadence,
    required this.power,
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
    relief: Color(0xFF3E5157),
    cadence: Color(0xFF6A4C9C),
    power: Color(0xFF8A5A00),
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
    relief: Color(0xFFA9BBC0),
    cadence: Color(0xFFB79CE6),
    power: Color(0xFFE3B04B),
  );

  /// Panneau sombre de l'enregistrement, dans les deux thèmes : encre de [light], gros chiffres
  /// blancs lisibles dehors, en mouvement.
  static const night = SillageColors(
    background: Color(0xFF13212A),
    surface: Color(0xFF1D2E38),
    ink: Color(0xFFFFFFFF),
    muted: Color(0xFFA9B7BC),
    line: Color(0xFF6C7B82),
    primary: Color(0xFF4FB8AD),
    onPrimary: Color(0xFF00211E),
    primarySoft: Color(0xFF173B39),
    track: Color(0xFFF06292),
    alert: Color(0xFFF2B8B5),
    relief: Color(0xFFA9BBC0),
    cadence: Color(0xFFB79CE6),
    power: Color(0xFFE3B04B),
  );

  /// Tracé coloré selon la vitesse, du plus lent au plus rapide : bleu, vert d'eau, jaune,
  /// orange, rouge (étapes assez proches pour que les teintes intermédiaires restent vives ;
  /// bleu et rouge se distinguent sans voir le vert). Les mêmes dans les deux thèmes, comme le
  /// fond OSM sur lequel elles se lisent.
  static const speedRamp = [
    Color(0xFF1F5FD0),
    Color(0xFF17A99A),
    Color(0xFFF6C927),
    Color(0xFFF4792B),
    Color(0xFFD0142C),
  ];

  /// Circuit à suivre, sous le tracé ; le même dans les deux thèmes, comme le fond OSM.
  static const circuit = Color(0xFF0E7C74);

  /// Liseré sombre sous le tracé coloré : le jaune se détache des routes claires.
  static const trackCasing = Color(0xFF13212A);

  /// Fond de carte OSM adouci, dans les deux thèmes : 48 % de sa saturation, puis 42 % de
  /// [_mapWhite] par-dessus. Le tracé et le circuit ressortent.
  static const mapFilter = ColorFilter.matrix(<double>[
    _grey * _r + _own, _grey * _g, _grey * _b, 0, _veil * _mapWhite, //
    _grey * _r, _grey * _g + _own, _grey * _b, 0, _veil * _mapWhite,
    _grey * _r, _grey * _g, _grey * _b + _own, 0, _veil * _mapWhite,
    0, 0, 0, 1, 0,
  ]);
  static const double _veil = 0.42, _mapWhite = 251;
  static const double _own = (1 - _veil) * 0.48, _grey = (1 - _veil) * 0.52;
  static const double _r = 0.299, _g = 0.587, _b = 0.114; // luminance (Rec. 601)

  /// Ombre des boutons posés sur la carte.
  static const mapShadow = Color(0x2913212A);

  /// Fond de l'attribution OpenStreetMap, lisible sur la carte.
  static const mapCredit = Color(0xCCFFFFFF);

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

  /// Courbes d'altitude, de cadence et de puissance (allure : [primary], cardio : [track]).
  final Color relief, cadence, power;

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
    Color? relief,
    Color? cadence,
    Color? power,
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
    relief: relief ?? this.relief,
    cadence: cadence ?? this.cadence,
    power: power ?? this.power,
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
      relief: Color.lerp(relief, other.relief, t)!,
      cadence: Color.lerp(cadence, other.cadence, t)!,
      power: Color.lerp(power, other.power, t)!,
    );
  }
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

/// Chiffres posés (totaux, distances) : serrés, chasse naturelle ; [size] en points.
TextStyle displayStyle(double size, Color color) => TextStyle(
  fontFamily: sillageFont,
  fontWeight: FontWeight.w600,
  fontSize: size,
  height: 1,
  letterSpacing: -0.02 * size,
  color: color,
);
