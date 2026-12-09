// Doublures des lecteurs de fichiers (lot S1) et outils de test de la couche données.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Dossier des sorties d'essai.
const fixtures = 'test/fixtures';

/// Ouvre une base neuve dans un dossier temporaire (SQLite par FFI).
Future<SillageStore> openTestStore() async {
  sqfliteFfiInit();
  final dir = await Directory.systemTemp.createTemp('sillage_test_');
  return SillageStore.open(dir, factory: databaseFactoryFfi);
}

/// Ferme la base et supprime son dossier.
Future<void> closeTestStore(SillageStore store) async {
  await store.close();
  await store.root.delete(recursive: true);
}

/// Doublure de `parseActivityFile` : GPX seulement (expressions régulières), `.gz` refusé ;
/// contenu sans point → `FormatException`, extension inconnue → `FormatException` ; [sport]
/// prioritaire sur le type du fichier.
Activity fakeParse(String fileName, Uint8List bytes, {Sport? sport}) {
  if (!fileName.toLowerCase().endsWith('.gpx')) {
    throw FormatException('Format inconnu : $fileName');
  }
  final xml = utf8.decode(bytes);
  final points = [
    for (final m in RegExp(
      r'<trkpt lat="([-\d.]+)" lon="([-\d.]+)">\s*(?:<ele>([-\d.]+)</ele>)?\s*<time>([^<]+)</time>',
    ).allMatches(xml))
      TrackPoint(
        time: DateTime.parse(m[4]!).toUtc(),
        lat: double.parse(m[1]!),
        lon: double.parse(m[2]!),
        ele: m[3] == null ? null : double.parse(m[3]!),
      ),
  ];
  if (points.isEmpty) throw const FormatException('Aucun point GPS dans le fichier.');
  final type = RegExp(r'<type>([^<]+)</type>').firstMatch(xml)?[1];
  final name = RegExp(r'<trk>\s*<name>([^<]*)</name>').firstMatch(xml)?[1] ?? '';
  return Activity(
    id: newId(),
    sport:
        sport ??
        switch (type) {
          'running' => Sport.run,
          'cycling' => Sport.ride,
          _ => Sport.walk,
        },
    name: name,
    start: points.first.time,
    points: points,
    source: ActivitySource.gpx,
  );
}

/// Doublure de `parseStravaActivitiesCsv` : colonnes fixes `Activity Date,Activity Name,
/// Activity Type,Filename`, sans guillemets ; date ISO 8601.
List<StravaArchiveEntry> fakeCsv(String csv) {
  final lines = const LineSplitter().convert(csv).where((l) => l.trim().isNotEmpty).toList();
  if (lines.isEmpty || !lines.first.contains('Filename')) {
    throw const FormatException('Colonne Filename absente.');
  }
  return [
    for (final line in lines.skip(1))
      if (line.split(',')[3].isNotEmpty)
        StravaArchiveEntry(
          date: DateTime.parse(line.split(',')[0]).toUtc(),
          name: line.split(',')[1],
          sport: line.split(',')[2] == 'Ride' ? Sport.ride : Sport.run,
          path: line.split(',')[3],
        ),
  ];
}

/// Activité de [n] points à 1 Hz, vers l'est à environ 3 m/s.
Activity sampleActivity({
  Sport sport = Sport.run,
  DateTime? start,
  int n = 120,
  String name = 'Essai',
}) {
  final t0 = start ?? DateTime.utc(2026, 11, 2, 7, 30);
  // Pause manuelle de 30 à 40 s : aucun point pendant la pause (règle du domaine).
  final points = [
    for (var i = 0; i < n; i++)
      if (i <= 30 || i >= 40)
        TrackPoint(
          time: t0.add(Duration(seconds: i)),
          lat: 48.834,
          lon: 2.44 + i * 0.00004,
          ele: 40 + i / 10,
          accuracy: 4,
          hr: i.isEven ? 140 : null,
        ),
  ];
  return Activity(
    id: newId(),
    sport: sport,
    name: name,
    start: t0,
    points: points,
    pauses: [TimeRange(t0.add(const Duration(seconds: 30)), t0.add(const Duration(seconds: 40)))],
    source: ActivitySource.record,
  );
}
