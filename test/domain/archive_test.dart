import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

const _dir = 'archive_strava';

String _csvWithDate(String date) =>
    'Activity Name,Activity Date,Activity Type,Filename\nX,"$date",Run,a.gpx\n';

void main() {
  group('parseStravaActivitiesCsv', () {
    final entries = parseStravaActivitiesCsv(fixtureText('$_dir/activities.csv'));

    test('extrait : lignes avec fichier, noms, sports, dates UTC, chemins', () {
      expect(entries.map((e) => e.path), [
        'activities/12000000001.gpx',
        'activities/12000000002.tcx.gz',
        'activities/12000000003.fit.gz',
        'activities/12000000005.gpx',
      ]);
      expect(entries.map((e) => e.sport), [Sport.run, Sport.run, Sport.ride, Sport.ride]);
      expect(entries[2].name, 'Sortie "longue", aller-retour');
      expect(entries[0].name, 'Footing émulateur');
      expect(entries[1].date, DateTime.utc(2026, 11, 2, 7, 30));
      expect(entries[2].date, DateTime.utc(2026, 11, 4, 13));
      expect(entries.every((e) => e.date.isUtc), isTrue);
    });

    test('en-têtes français (relecture S4 3.5) : mêmes lignes', () {
      const csv =
          "ID de l'activité,Date de l’activité,Nom de l'activité,Type d'activité,Nom du fichier\n"
          '1,"9 déc. 2026, 07:30:00",Footing,Course à pied,activities/1.gpx\n'
          '2,"9 déc. 2026, 18:00:00",Saisie,Marche,\n';
      final rows = parseStravaActivitiesCsv(csv);
      expect(rows.single.name, 'Footing');
      expect(rows.single.sport, Sport.run);
      expect(rows.single.path, 'activities/1.gpx');
    });

    test('chaque fichier de l\'extrait se lit, avec le sport de la ligne', () {
      for (final e in entries) {
        final bytes = File('test/fixtures/$_dir/${e.path}').readAsBytesSync();
        final a = parseActivityFile(e.path, bytes, sport: e.sport);
        expect(a.sport, e.sport);
        expect(a.start.difference(e.date).inSeconds.abs(), lessThanOrEqualTo(60));
      }
    });

    test('GPX vélo sans type : aucun point perdu avec le sport de la ligne', () {
      final e = entries.last;
      final bytes = File('test/fixtures/$_dir/${e.path}').readAsBytesSync();
      expect(parseActivityFile(e.path, bytes, sport: e.sport).points, hasLength(300));
      // Sans le sport (S5) : « autre », plafond large, aucun point perdu non plus.
      final unknown = parseActivityFile(e.path, bytes);
      expect(unknown.sport, Sport.other);
      expect(unknown.points, hasLength(300));
    });

    test('colonnes repérées par leur nom ; colonne manquante, vide, tronqué : refusés', () {
      const csv =
          'Filename,Activity Type,Activity Date,Activity Name\r\n'
          'x.fit,Ride,"Jan 3, 2026, 12:05:09 AM",Nuit\r\n'
          ',Walk,"Jan 4, 2026, 12:00:00 PM",Sans fichier\r\n';
      final e = parseStravaActivitiesCsv(csv).single;
      expect((e.name, e.sport, e.path), ('Nuit', Sport.ride, 'x.fit'));
      expect(e.date, DateTime.utc(2026, 1, 3, 0, 5, 9));
      expect(
        () => parseStravaActivitiesCsv('Activity Name,Activity Type,Filename\n'),
        _refused(FileError.csvColumn, 'Activity Date'),
      );
      expect(() => parseStravaActivitiesCsv(''), _refused(FileError.csvEmpty));
      expect(() => parseStravaActivitiesCsv('Activity Name\n"ouvert'), _refused(FileError.corrupt));
    });

    test('formats de date : anglais (12 h), espaces insécables, français, ISO', () {
      DateTime d(String s) => parseStravaActivitiesCsv(_csvWithDate(s)).single.date;
      expect(d('Dec 9, 2026, 12:30:00 PM'), DateTime.utc(2026, 12, 9, 12, 30));
      expect(d('Dec 9, 2026, 12:30:00 AM'), DateTime.utc(2026, 12, 9, 0, 30));
      expect(d('Mar 15, 2024, 7:12:33 PM'), DateTime.utc(2024, 3, 15, 19, 12, 33));
      expect(d('9 déc. 2026, 07:30:00'), DateTime.utc(2026, 12, 9, 7, 30));
      expect(d('14 juil. 2026 18:02:00'), DateTime.utc(2026, 7, 14, 18, 2));
      expect(d('2026-12-09 07:30:00'), DateTime.utc(2026, 12, 9, 7, 30));
      expect(() => d('hier matin'), _refused(FileError.csvDate, '1'));
    });
  });

  test('sportFromStravaType : libellés anglais et français, casse, inconnu', () {
    const cases = {
      'Run': Sport.run,
      'Trail Run': Sport.run,
      'Virtual Run': Sport.run,
      'Ride': Sport.ride,
      'Virtual Ride': Sport.ride,
      'E-Bike Ride': Sport.ride,
      'Mountain Bike Ride': Sport.ride,
      'Gravel Ride': Sport.ride,
      'Walk': Sport.walk,
      'Hike': Sport.hike,
      ' hike ': Sport.hike,
      'RUN': Sport.run,
      'Course à pied': Sport.run,
      'Vélo': Sport.ride,
      'VTT': Sport.ride,
      'Marche': Sport.walk,
      'Randonnée': Sport.hike,
      'Swim': Sport.other,
      'Alpine Ski': Sport.other,
      'Nordic Ski': Sport.other,
      'Inline Skate': Sport.other,
      'Kayaking': Sport.other,
      'Workout': Sport.other,
      '': Sport.other,
    };
    for (final MapEntry(key: type, value: sport) in cases.entries) {
      expect(sportFromStravaType(type), sport, reason: type);
    }
  });

  group('parseActivityFile', () {
    test('extensions sans casse, .gz, BOM et espaces en tête', () {
      final gpx = fixtureText('emulateur_1km.gpx');
      final bom = utf8.encode('﻿  \n$gpx');
      expect(parseActivityFile('Sortie.GPX', Uint8List.fromList(bom)).points, hasLength(331));
      final gz = GZipCodec().encode(utf8.encode(gpx));
      expect(parseActivityFile('sortie.gpx.GZ', Uint8List.fromList(gz)).source, 'gpx');
      final fit = fixtureBytes('course_portion_b.fit');
      expect(parseActivityFile('B.Fit', fit).source, 'fit');
      final tcx = Uint8List.fromList(utf8.encode(fixtureText('course_boucle_5km.tcx')));
      expect(parseActivityFile('boucle.tcx', tcx).source, 'tcx');
    });

    test('extension inconnue, .gz corrompu', () {
      expect(
        () => parseActivityFile('photo.jpg', Uint8List(3)),
        throwsA(
          isA<FileFormatException>()
              .having((e) => e.error, 'error', FileError.unsupported)
              .having((e) => e.message, 'detail', 'photo.jpg'),
        ),
      );
      expect(
        () => parseActivityFile('a.fit.gz', Uint8List.fromList([1, 2, 3, 4, 5])),
        throwsA(isA<FileFormatException>().having((e) => e.error, 'error', FileError.corrupt)),
      );
    });
  });
}

/// Refus du lecteur : code [error] (traduit par l'écran) et détail technique [detail].
Matcher _refused(FileError error, [String? detail]) => throwsA(
  isA<FileFormatException>()
      .having((e) => e.error, 'error', error)
      .having((e) => e.message, 'detail', detail ?? anything),
);
