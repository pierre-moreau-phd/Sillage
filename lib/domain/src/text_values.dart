/// Lecture des valeurs texte des fichiers importés : sports, dates.
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import '../sport.dart';

const Map<String, String> _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c',
};

/// [label] en minuscules, sans accents, sans espaces ni ponctuation (`E-Bike Ride` → `ebikeride`).
String normalizeLabel(String label) {
  final b = StringBuffer();
  for (final ch in label.toLowerCase().split('')) {
    final c = _accents[ch] ?? ch;
    final u = c.codeUnitAt(0);
    if ((u >= 0x61 && u <= 0x7A) || (u >= 0x30 && u <= 0x39)) b.write(c);
  }
  return b.toString();
}

const Map<String, Sport> _exact = {
  // Course.
  'run': Sport.run, 'running': Sport.run, 'trailrun': Sport.run, 'trailrunning': Sport.run,
  'virtualrun': Sport.run, 'treadmill': Sport.run, 'streetrunning': Sport.run,
  'trackrunning': Sport.run, 'courseapied': Sport.run, 'course': Sport.run,
  'coursesursentier': Sport.run, 'coursevirtuelle': Sport.run, 'trail': Sport.run,
  // Vélo.
  'ride': Sport.ride, 'cycling': Sport.ride, 'biking': Sport.ride, 'bike': Sport.ride,
  'virtualride': Sport.ride, 'ebikeride': Sport.ride, 'mountainbikeride': Sport.ride,
  'gravelride': Sport.ride, 'emountainbikeride': Sport.ride, 'roadbiking': Sport.ride,
  'mountainbiking': Sport.ride, 'gravelcycling': Sport.ride, 'ebiking': Sport.ride,
  'velo': Sport.ride, 'sortievelo': Sport.ride, 'velovirtuel': Sport.ride, 'vtt': Sport.ride,
  'veloelectrique': Sport.ride, 'vttelectrique': Sport.ride, 'velogravel': Sport.ride,
  // Marche et randonnée.
  'walk': Sport.walk, 'walking': Sport.walk, 'marche': Sport.walk, 'hike': Sport.hike,
  'hiking': Sport.hike, 'randonnee': Sport.hike, 'rando': Sport.hike,
  'mountaineering': Sport.hike,
  // Types numériques des anciens GPX de Strava.
  '1': Sport.ride, '4': Sport.hike, '9': Sport.run, '10': Sport.walk,
};

/// Sport d'un libellé de fichier ou d'archive (`running`, `Ride`, `Course à pied`, `9`…) ;
/// null si rien ne correspond. Correspondance exacte d'abord, puis mots-clés (vélo d'abord).
Sport? sportFromLabel(String label) {
  final key = normalizeLabel(label);
  if (key.isEmpty) return null;
  final exact = _exact[key];
  if (exact != null) return exact;
  bool has(List<String> words) => words.any(key.contains);
  if (has(const ['bike', 'ride', 'cycl', 'velo', 'vtt'])) return Sport.ride;
  if (has(const ['run', 'course', 'jog', 'footing'])) return Sport.run;
  if (has(const ['hik', 'rando', 'trek'])) return Sport.hike;
  if (has(const ['walk', 'marche'])) return Sport.walk;
  return null;
}

final RegExp _isoZone = RegExp(r'([zZ]|[+-]\d{2}(:?\d{2})?)$');
final RegExp _isoShape = RegExp(r'^\d{4}-\d{2}-\d{2}([T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?)?');
final RegExp _longFraction = RegExp(r'(\.\d{6})\d+');

/// Instant ISO 8601 en UTC ; sans fuseau, le texte est lu comme de l'UTC (règle GPX et TCX).
/// Null si le texte n'est pas une date.
DateTime? parseIsoUtc(String text) {
  var t = text.trim();
  if (!_isoShape.hasMatch(t)) return null;
  t = t.replaceFirstMapped(_longFraction, (m) => m[1]!);
  if (!_isoZone.hasMatch(t.substring(10))) t = '${t}Z';
  try {
    return DateTime.parse(t).toUtc();
  } on FormatException {
    return null;
  }
}

/// Mois d'un nom anglais ou français, abrégé ou non (`Dec`, `déc.`, `juil.`) ; null sinon.
int? monthFromName(String name) {
  final n = normalizeLabel(name);
  if (n.startsWith('juin')) return 6;
  if (n.startsWith('juil')) return 7;
  if (n.length < 3) return n == 'mai' ? 5 : null;
  const months = {
    'jan': 1, 'feb': 2, 'fev': 2, 'mar': 3, 'apr': 4, 'avr': 4, 'may': 5, 'mai': 5, //
    'jun': 6, 'jul': 7, 'aug': 8, 'aou': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };
  return months[n.substring(0, 3)];
}

final RegExp _english = RegExp(
  r'^([A-Za-z]+)\.? (\d{1,2}),? (\d{4}),? (\d{1,2}):(\d{2})(?::(\d{2}))? ?([AaPp][Mm])?$',
);
final RegExp _french = RegExp(
  r'^(\d{1,2}) ([^\d\s,]+)\.? (\d{4}),? (?:à )?(\d{1,2})[:h](\d{2})(?::(\d{2}))?$',
);

/// Date de l'archive Strava, écrite en UTC : `Dec 9, 2026, 7:30:00 AM` (format anglais), ou
/// `9 déc. 2026, 07:30:00` (archive en français), ou ISO 8601. Null si illisible.
DateTime? parseStravaDate(String text) {
  final t = text.replaceAll(RegExp(r'[\s  ]+'), ' ').trim();
  final en = _english.firstMatch(t);
  if (en != null) {
    var hour = int.parse(en[4]!);
    final ampm = en[7]?.toLowerCase();
    if (ampm != null) {
      if (hour < 1 || hour > 12) return null;
      hour = hour % 12 + (ampm == 'pm' ? 12 : 0);
    }
    return _utc(int.parse(en[3]!), monthFromName(en[1]!), int.parse(en[2]!), hour, en[5], en[6]);
  }
  final fr = _french.firstMatch(t);
  if (fr != null) {
    final day = int.parse(fr[1]!), hour = int.parse(fr[4]!);
    return _utc(int.parse(fr[3]!), monthFromName(fr[2]!), day, hour, fr[5], fr[6]);
  }
  return parseIsoUtc(t);
}

DateTime? _utc(int year, int? month, int day, int hour, String? minute, String? second) {
  final m = int.parse(minute!), s = int.parse(second ?? '0');
  if (month == null || day < 1 || day > 31 || hour > 23 || m > 59 || s > 59) return null;
  return DateTime.utc(year, month, day, hour, m, s);
}
