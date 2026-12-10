import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/domain/src/fit_decoder.dart';

import '../../tool/parcours/fit_writer.dart' as writer;
import 'helpers.dart';

/// Refus du lecteur : code [error] (traduit par l'écran), détail technique contenant [text].
Matcher _refused(FileError error, [String text = '']) => throwsA(
  isA<FileFormatException>()
      .having((e) => e.error, 'error', error)
      .having((e) => e.message, 'message', contains(text)),
);

/// Petit FIT : séance (sport, sous-sport) facultative et trois points.
Uint8List _small({int? sport, int? subSport, bool bigEndian = false}) {
  final w = writer.FitWriter(bigEndian: bigEndian);
  final ts = writer.fitSeconds(t0);
  w.define(0, 20, const [
    (253, 4, writer.FitBase.uint32),
    (0, 4, writer.FitBase.sint32),
    (1, 4, writer.FitBase.sint32),
    (3, 1, writer.FitBase.uint8),
  ]);
  for (var i = 0; i < 3; i++) {
    w.write(0, [
      ts + i,
      writer.semicircles(lat0),
      writer.semicircles(lon0 + eastDegrees(i * 3.0)),
      140,
    ]);
  }
  if (sport != null || subSport != null) {
    w
      ..define(1, 18, const [(5, 1, writer.FitBase.enum_), (6, 1, writer.FitBase.enum_)])
      ..write(1, [sport, subSport]);
  }
  return w.finish();
}

/// Fichier FIT de 14 octets d'en-tête autour des octets de données [data].
Uint8List _wrap(List<int> data) {
  final out = Uint8List(14 + data.length + 2)..setAll(14, data);
  final h = ByteData.sublistView(out)
    ..setUint8(0, 14)
    ..setUint8(1, 0x20)
    ..setUint32(4, data.length, Endian.little);
  out.setAll(8, '.FIT'.codeUnits);
  h
    ..setUint16(12, writer.fitCrc(out, 0, 12), Endian.little)
    ..setUint16(14 + data.length, writer.fitCrc(out, 0, 14 + data.length), Endian.little);
  return out;
}

void main() {
  final bBytes = fixtureBytes('course_portion_b.fit');

  test('CRC FIT : valeur de contrôle de CRC-16/ARC (« 123456789 » → 0xBB3D)', () {
    final data = Uint8List.fromList(ascii.encode('123456789'));
    expect(fitCrc(data, 0, data.length), 0xBB3D);
    expect(writer.fitCrc(data, 0, data.length), 0xBB3D);
  });

  test('course B (petit-boutiste, compressé, développeur, redéfinitions) = GPX B', () {
    final fit = parseFit(bBytes);
    final gpx = gpxFixture('course_portion_b.gpx');
    expect(fit.sport, Sport.run);
    expect(fit.source, ActivitySource.fit);
    expect(fit.name, '');
    expect(fit.pauses, isEmpty);
    // Les deux points sans position, avant le signal GPS, sont ignorés.
    expect(fit.start, gpx.start);
    expect(fit.points, hasLength(gpx.points.length));
    for (var i = 0; i < gpx.points.length; i++) {
      final p = fit.points[i], q = gpx.points[i];
      expect(p.time, q.time); // y compris les horodatages compressés (un point sur dix)
      expect(distanceMeters(p.lat, p.lon, q.lat, q.lon), lessThan(0.006));
      expect(p.ele!, closeTo(q.ele!, 0.11));
      expect(p.hr == null, i % 97 == 50); // cardio invalide (0xFF) → null
    }
    expect(computeStats(fit).distance, closeTo(computeStats(gpx).distance, 0.1));
  });

  test('vélo (gros-boutiste, en-tête de 12 octets) : pause du chrono gardée', () {
    final bytes = fixtureBytes('velo_aller_retour_20km.fit');
    expect(bytes[0], 12);
    final fit = parseFit(bytes);
    expect(fit.sport, Sport.ride);
    expect(fit.pauses, hasLength(1));
    expect(fit.pauses.single.seconds, 60);
    expect(fit.points, hasLength(2923 - 59));
    final s = computeStats(fit);
    expect(s.elapsed, 2922);
    expect(s.moving, closeTo(2862, 2)); // 47:42
    // Relecture S4 7.3 : au lieu de ± 1 % (200 m), la distance des mêmes points lus dans le GPX
    // (sans ceux de l'arrêt, avec la même pause), au centimètre près (arrondi des semicercles).
    final gpx = gpxFixture('velo_aller_retour_20km.gpx');
    final pause = fit.pauses.single;
    final same = [
      for (final p in gpx.points)
        if (!p.time.isAfter(pause.start) || !p.time.isBefore(pause.end)) p,
    ];
    expect(same, hasLength(fit.points.length));
    final reference = computeStats(activityOf(same, sport: Sport.ride, pauses: fit.pauses));
    expect(s.distance, closeTo(reference.distance, 0.05));
    expect(s.avgHr, isNotNull);
  });

  test('tapis sans GPS : refusé avec un message clair', () {
    expect(
      () => parseFit(fixtureBytes('tapis_sans_gps.fit')),
      throwsA(isA<NoTrackException>().having((e) => e.error, 'error', FileError.noPosition)),
    );
  });

  test('CRC à 0 (non calculés) tolérés', () {
    final copy = Uint8List.fromList(bBytes);
    copy[12] = 0;
    copy[13] = 0;
    copy[copy.length - 1] = 0;
    copy[copy.length - 2] = 0;
    expect(parseFit(copy).points, hasLength(926));
  });

  test('CRC faux : fichier ou en-tête corrompu', () {
    final data = Uint8List.fromList(bBytes)..[500] ^= 0x01;
    expect(() => parseFit(data), _refused(FileError.corrupt, 'CRC du fichier'));
    final header = Uint8List.fromList(bBytes)..[2] ^= 0x01;
    expect(() => parseFit(header), _refused(FileError.corrupt, 'en-tête'));
  });

  test('erreurs claires : pas un FIT, tronqué, type local non défini, vide', () {
    expect(
      () => parseFit(Uint8List.fromList(utf8.encode('<gpx>...</gpx>'))),
      _refused(FileError.corrupt, '.FIT'),
    );
    expect(
      () => parseFit(Uint8List.sublistView(bBytes, 0, 1000)),
      _refused(FileError.corrupt, 'tronqué'),
    );
    expect(() => parseFit(_wrap([0x05, 1, 2, 3])), _refused(FileError.corrupt, 'sans définition'));
    expect(() => parseFit(Uint8List(0)), _refused(FileError.corrupt, 'trop court'));
    expect(() => parseFit(_wrap([])), _refused(FileError.noPoints));
  });

  test('sport : séance, sous-sport, défaut autre, sport imposé', () {
    expect(parseFit(_small(sport: 17)).sport, Sport.hike);
    expect(parseFit(_small(sport: 21)).sport, Sport.ride);
    expect(parseFit(_small(sport: 0, subSport: 7)).sport, Sport.ride);
    expect(parseFit(_small(sport: 11)).sport, Sport.walk);
    expect(parseFit(_small()).sport, Sport.other);
    expect(parseFit(_small(), sport: Sport.ride).sport, Sport.ride);
    expect(parseFit(_small(sport: 1, bigEndian: true)).points.map((p) => p.hr), [140, 140, 140]);
  });

  test('fichiers enchaînés : les messages des deux sont lus', () {
    final chained = Uint8List.fromList([..._small(sport: 1), ...bBytes]);
    final a = parseFit(chained);
    expect(a.points, hasLength(3 + 926));
    expect(a.sport, Sport.run);
  });

  test('décodeur : messages, vitesse « enhanced », champ développeur sauté', () {
    final messages = decodeFit(bBytes);
    expect(messages.map((m) => m.global).toSet(), {0, 207, 206, 21, 20, 19, 18, 34});
    final records = messages.where((m) => m.global == 20).toList();
    expect(records, hasLength(928));
    final speed = records[10].number(73)! / 1000; // mm/s → m/s
    expect(speed, closeTo(1000 / 315, 0.2)); // allure de B, environ 5:15/km
    expect(records.first.fields.containsKey(0), isFalse); // position invalide : omise
    final description = messages.firstWhere((m) => m.global == 206);
    expect(description.fields[3], 'Puissance');
  });
}
