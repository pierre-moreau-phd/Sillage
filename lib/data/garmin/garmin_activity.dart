/// Résumé d'une activité Garmin (liste de l'API personnelle), sport Sillage correspondant, et
/// fichier d'origine tiré du zip téléchargé.
library;

import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../domain/domain.dart';
import '../importer.dart' show maxImportBytes;

/// Une activité de la liste Garmin (`SummarizedActivityDTO`, champs utiles seulement).
class GarminActivity {
  /// Crée un résumé.
  const GarminActivity({
    required this.id,
    required this.start,
    this.name,
    this.typeKey,
    this.hasTrack,
    this.figures = (vo2max: null, ascent: null, descent: null),
    this.elapsed,
  });

  /// Lit un résumé ; null sans `activityId` ou sans départ lisible. [located] : la liste donne la
  /// position de départ des sorties qui en ont une ; son absence veut alors dire « sans tracé ».
  static GarminActivity? fromJson(Object? json, {bool located = false}) {
    if (json is! Map<String, Object?>) return null;
    final id = json['activityId'];
    final start = _start(json);
    if (id is! num || start == null) return null;
    final type = json['activityType'];
    final name = json['activityName'];
    final polyline = json['hasPolyline'];
    double? figure(String key, {bool zero = true}) => switch (json[key]) {
      final num v when v > 0 || (zero && v == 0) => v.toDouble(),
      _ => null,
    };
    final elapsed = json['elapsedDuration'];
    return GarminActivity(
      id: id.toInt(),
      start: start,
      name: name is String && name.trim().isNotEmpty ? name.trim() : null,
      typeKey: type is Map<String, Object?> && type['typeKey'] is String
          ? type['typeKey']! as String
          : null,
      hasTrack: polyline is bool ? polyline : (located ? json['startLatitude'] is num : null),
      figures: (
        vo2max: figure('vO2MaxValue', zero: false),
        ascent: figure('elevationGain'),
        descent: figure('elevationLoss'),
      ),
      elapsed: elapsed is num ? Duration(seconds: elapsed.round()) : null,
    );
  }

  /// Identifiant Garmin.
  final int id;

  /// Départ, en UTC (`beginTimestamp`, sinon `startTimeGMT`).
  final DateTime start;

  /// Nom donné par Garmin Connect, s'il en a un.
  final String? name;

  /// Type Garmin (`running`, `road_biking`…), s'il est donné.
  final String? typeKey;

  /// `hasPolyline`, sinon la présence de `startLatitude` (l'API personnelle ne donne pas le
  /// premier, vu le 18-12-2026) : faux pour une séance sans tracé (tapis, salle) ; null si inconnu.
  final bool? hasTrack;

  /// VO2 max estimée par la montre (absente du fichier FIT) et dénivelé corrigé par Garmin.
  final SummaryFigures figures;

  /// Durée totale, pauses comprises, si elle est donnée.
  final Duration? elapsed;

  /// Sport Sillage du type Garmin ; null s'il ne correspond à aucun (le FIT décide alors).
  Sport? get sport => garminSport(typeKey);

  static DateTime? _start(Map<String, Object?> json) {
    final ms = json['beginTimestamp'];
    if (ms is num) return DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true);
    final gmt = json['startTimeGMT'];
    if (gmt is String) return DateTime.tryParse('${gmt.trim().replaceFirst(' ', 'T')}Z');
    return null;
  }
}

/// Résumés d'une réponse de liste : un tableau (Swagger), ou un objet qui en contient un sous
/// `activities` ou `activityList` (tolérance reprise du client d'exemple officiel).
/// Lève `FormatException` pour toute autre forme.
List<GarminActivity> parseGarminActivities(Object? json) {
  final list = switch (json) {
    final List<Object?> l => l,
    {'activities': final List<Object?> l} => l,
    {'activityList': final List<Object?> l} => l,
    _ => throw const FormatException('Liste Garmin inattendue.'),
  };
  final located = list.any((i) => i is Map<String, Object?> && i['startLatitude'] is num);
  return [for (final item in list) ?GarminActivity.fromJson(item, located: located)];
}

/// Sport Sillage d'un type Garmin (`activityType.typeKey`) ; null si aucun ne correspond.
///
/// Course : `running`, `trail_running`, `track_running`, `street_running`, `treadmill_running`,
/// `ultra_run`, `obstacle_run`… (tout type qui contient `run`) ; vélo : `cycling`,
/// `road_biking`, `mountain_biking`, `gravel_cycling`, `e_bike_*`… (`cycl`, `bik`, `ride`) ;
/// randonnée : `hiking`, `mountaineering`, `snow_shoe*` ; marche : `walking`,
/// `casual_walking`, `speed_walking`… (`walk`). La moto (`motorcycling`…) n'est pas du vélo. Un
/// type inconnu (ski, kayak, moto…) rend null : la synchro prend le sport lu dans le FIT, sinon
/// `Sport.other` (jamais la marche par défaut).
Sport? garminSport(String? typeKey) {
  final key = typeKey?.toLowerCase();
  if (key == null || key.isEmpty) return null;
  if (key.contains('hik') || key.contains('mountaineering') || key.startsWith('snow_shoe')) {
    return Sport.hike;
  }
  if (key.contains('motor')) return null;
  if (key.contains('cycl') || key.contains('bik') || key.contains('ride')) return Sport.ride;
  if (key.contains('run')) return Sport.run;
  if (key.contains('walk')) return Sport.walk;
  return null;
}

/// Fichier d'activité d'un téléchargement Garmin : la première entrée `.fit`, `.gpx` ou `.tcx`
/// du zip, ou le contenu tel quel s'il est déjà un FIT (signature `.FIT`). Le nom rendu garde
/// l'extension, qui choisit le lecteur. Lève `FileFormatException` sinon (`corrupt`,
/// `tooLarge`, `unsupported`).
({String name, Uint8List bytes}) garminActivityFile(int id, Uint8List download) {
  if (_isFit(download)) return (name: 'garmin-$id.fit', bytes: download);
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(download);
  } on Object {
    throw const FileFormatException(FileError.corrupt, 'zip Garmin attendu');
  }
  for (final entry in archive) {
    final lower = entry.name.toLowerCase();
    final ext = const ['.fit', '.gpx', '.tcx'].where(lower.endsWith).firstOrNull;
    if (entry.isFile && ext != null) {
      if (entry.size > maxImportBytes) throw const FileFormatException(FileError.tooLarge);
      return (name: 'garmin-$id$ext', bytes: entry.readBytes() ?? Uint8List(0));
    }
  }
  throw const FileFormatException(FileError.unsupported, 'zip Garmin sans FIT, GPX ni TCX');
}

bool _isFit(Uint8List b) =>
    b.length > 12 && b[8] == 0x2E && b[9] == 0x46 && b[10] == 0x49 && b[11] == 0x54;
