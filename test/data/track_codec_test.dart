import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/track_codec.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_files.dart';

void main() {
  test('aller-retour : mêmes points à la quantification près, valeurs absentes gardées', () {
    final points = [
      TrackPoint(time: DateTime.utc(2026, 12, 1, 9), lat: 48.8299629, lon: 2.4235782),
      TrackPoint(
        time: DateTime.utc(2026, 12, 1, 9, 0, 1, 250),
        lat: -33.123456789,
        lon: -70.987654321,
        ele: -12.345,
        accuracy: 3.5,
        hr: 152,
        cadence: 172,
        power: 0,
      ),
      TrackPoint(time: DateTime.utc(2026, 12, 1, 9, 0, 2), lat: 0, lon: 179.9999999, ele: 8848.86),
    ];
    final back = decodeTrack(encodeTrack(points));
    expect(back, hasLength(3));
    for (var i = 0; i < points.length; i++) {
      expect(back[i].time, points[i].time);
      expect(back[i].lat, closeTo(points[i].lat, 1e-7));
      expect(back[i].lon, closeTo(points[i].lon, 1e-7));
      expect(back[i].hr, points[i].hr);
      expect(back[i].cadence, points[i].cadence);
      expect(back[i].power, points[i].power);
      expect(back[i].ele == null, points[i].ele == null);
      expect(back[i].accuracy == null, points[i].accuracy == null);
    }
    expect(back[1].ele, closeTo(-12.345, 0.005));
    expect(back[2].ele, closeTo(8848.86, 0.005));
    expect(back[1].accuracy, 3.5);
    expect(back.first.time.isUtc, isTrue);
  });

  test('version 1 (sans cadence ni puissance) : toujours lisible', () {
    final points = sampleActivity().points;
    final bytes = encodeTrack(points);
    expect(bytes[4], 3);
    for (final version in [1, 2]) {
      bytes[4] = version; // mêmes octets : ces versions n'avaient seulement pas tous les drapeaux
      expect(decodeTrack(bytes), hasLength(points.length));
      expect(decodeTrackPath(bytes), hasLength(points.length));
    }
  });

  test('distance de la montre : au centimètre, aussi après un point sans elle', () {
    final points = [
      for (final (i, m) in [187.04, 189.5, null, 5012.62].indexed)
        TrackPoint(time: DateTime.utc(2026, 12, 1, 9, 0, i), lat: 48, lon: 2, odometer: m),
    ];
    final bytes = encodeTrack(points);
    expect([for (final p in decodeTrack(bytes)) p.odometer], [187.04, 189.5, null, 5012.62]);
    expect(decodeTrackPath(bytes), hasLength(4));
  });

  test('chemin seul : cadence et puissance sautées', () {
    final points = [
      for (var i = 0; i < 3; i++)
        TrackPoint(
          time: DateTime.utc(2026, 12, 1, 9, 0, i),
          lat: 48.0 + i,
          lon: 2,
          hr: 140,
          cadence: 170,
          power: 300,
        ),
    ];
    expect(decodeTrackPath(encodeTrack(points)), [(48.0, 2.0), (49.0, 2.0), (50.0, 2.0)]);
  });

  test('coordonnées à 7 décimales relues à l’identique (cas des fichiers GPX)', () {
    final points = sampleActivity().points;
    final rounded = [
      for (final p in points)
        TrackPoint(
          time: p.time,
          lat: double.parse(p.lat.toStringAsFixed(7)),
          lon: double.parse(p.lon.toStringAsFixed(7)),
          ele: p.ele,
          accuracy: p.accuracy,
          hr: p.hr,
        ),
    ];
    final back = decodeTrack(encodeTrack(rounded));
    expect([for (final p in back) (p.lat, p.lon)], [for (final p in rounded) (p.lat, p.lon)]);
  });

  test('compact : moins de 13 octets par point à 1 Hz', () {
    final points = sampleActivity(n: 3600).points;
    final bytes = encodeTrack(points);
    expect(bytes.length / points.length, lessThan(13));
  });

  test('tracé vide', () {
    expect(decodeTrack(encodeTrack(const [])), isEmpty);
  });

  test('fichier tronqué, inconnu ou d’une autre version refusé', () {
    final bytes = encodeTrack(sampleActivity().points);
    expect(
      () => decodeTrack(Uint8List.sublistView(bytes, 0, bytes.length - 3)),
      throwsFormatException,
    );
    expect(() => decodeTrack(Uint8List.fromList([1, 2, 3])), throwsFormatException);
    final otherVersion = Uint8List.fromList(bytes)..[4] = 9;
    expect(() => decodeTrack(otherVersion), throwsFormatException);
    final notTrack = Uint8List.fromList(bytes)..[0] = 0x41;
    expect(() => decodeTrack(notTrack), throwsFormatException);
  });

  test('points dans le désordre refusés', () {
    final a = sampleActivity().points;
    expect(() => encodeTrack([a[1], a[0]]), throwsArgumentError);
  });
}
