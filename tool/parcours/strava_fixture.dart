// Faux extrait d'archive de compte Strava : `activities.csv` à la manière de l'export réel et
// un dossier `activities/` avec des fichiers `.gpx`, `.tcx.gz` et `.fit.gz`.

import 'dart:io';

/// Une ligne de l'extrait : identifiant, date (texte de l'export), nom, type, description,
/// durée (s), distance (m), fichier (vide pour une activité saisie à la main).
typedef ArchiveRow = ({
  int id,
  String date,
  String name,
  String type,
  String description,
  int elapsed,
  double meters,
  String file,
});

/// En-tête de l'export réel (extrait) : `Elapsed Time` et `Distance` y figurent deux fois.
const List<String> archiveHeader = [
  'Activity ID',
  'Activity Date',
  'Activity Name',
  'Activity Type',
  'Activity Description',
  'Elapsed Time',
  'Distance',
  'Max Heart Rate',
  'Relative Effort',
  'Commute',
  'Activity Private Note',
  'Activity Gear',
  'Filename',
  'Athlete Weight',
  'Bike Weight',
  'Elapsed Time',
  'Moving Time',
  'Distance',
];

String _cell(String v) => v.contains(RegExp('[",\n\r]')) ? '"${v.replaceAll('"', '""')}"' : v;

/// Date au format de l'export anglais : `Dec 9, 2026, 7:30:00 AM` (UTC).
String stravaDate(DateTime t) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final u = t.toUtc();
  final h12 = u.hour % 12 == 0 ? 12 : u.hour % 12;
  final mm = u.minute.toString().padLeft(2, '0'), ss = u.second.toString().padLeft(2, '0');
  return '${months[u.month - 1]} ${u.day}, ${u.year}, $h12:$mm:$ss ${u.hour < 12 ? 'AM' : 'PM'}';
}

/// Texte de `activities.csv` (fins de ligne LF, champs entre guillemets si besoin).
String archiveCsv(List<ArchiveRow> rows) {
  final b = StringBuffer()..writeln(archiveHeader.join(','));
  for (final r in rows) {
    final km = (r.meters / 1000).toStringAsFixed(2);
    b.writeln(
      [
        '${r.id}',
        r.date,
        r.name,
        r.type,
        r.description,
        '${r.elapsed}',
        km,
        '',
        '',
        'false',
        '',
        '',
        r.file,
        '',
        '',
        '${r.elapsed}.0',
        '',
        r.meters.toStringAsFixed(1),
      ].map(_cell).join(','),
    );
  }
  return b.toString();
}

/// Écrit l'extrait dans [dir] : `activities.csv` et les fichiers de [files] (chemin relatif →
/// octets ; ceux en `.gz` sont compressés ici).
void writeArchive(Directory dir, List<ArchiveRow> rows, Map<String, List<int>> files) {
  Directory('${dir.path}/activities').createSync(recursive: true);
  File('${dir.path}/activities.csv').writeAsStringSync(archiveCsv(rows));
  for (final MapEntry(key: path, value: bytes) in files.entries) {
    final data = path.endsWith('.gz') ? GZipCodec(level: 9).encode(bytes) : bytes;
    File('${dir.path}/$path').writeAsBytesSync(data);
  }
}
