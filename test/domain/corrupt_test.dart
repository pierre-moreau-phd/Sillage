// Fichiers tronqués ou corrompus : les lecteurs ne laissent sortir que des FormatException.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/domain/src/fit_decoder.dart';
import 'package:sillage/domain/src/xml_lite.dart';

import 'helpers.dart';

/// Appelle [read] ; échoue si une exception autre que `FormatException` en sort.
void _onlyFormatException(String what, void Function() read) {
  try {
    read();
  } on FormatException {
    // attendu
  } catch (e) {
    fail('$what : ${e.runtimeType} au lieu de FormatException ($e)');
  }
}

/// Longueurs de coupe : les 40 premiers octets puis 60 coupes réparties.
Iterable<int> _cuts(int length) sync* {
  for (var i = 0; i < math.min(40, length); i++) {
    yield i;
  }
  for (var k = 1; k < 60; k++) {
    yield length * k ~/ 60;
  }
}

/// [count] copies de [bytes] avec 1 à 4 octets changés au hasard (graine fixe).
Iterable<Uint8List> _flips(Uint8List bytes, int count, {bool zeroCrc = false}) sync* {
  final rng = math.Random(20261209);
  for (var k = 0; k < count; k++) {
    final copy = Uint8List.fromList(bytes);
    for (var n = 0; n <= rng.nextInt(4); n++) {
      copy[rng.nextInt(copy.length)] = rng.nextInt(256);
    }
    if (zeroCrc) {
      // CRC à 0 : le lecteur ne peut plus détecter la corruption et décode tout.
      copy
        ..[12] = 0
        ..[13] = 0
        ..[copy.length - 1] = 0
        ..[copy.length - 2] = 0;
    }
    yield copy;
  }
}

void main() {
  for (final file in ['course_portion_b.fit', 'velo_aller_retour_20km.fit', 'tapis_sans_gps.fit']) {
    test('$file tronqué ou corrompu (CRC vérifié ou à 0)', () {
      final bytes = fixtureBytes(file);
      for (final cut in _cuts(bytes.length)) {
        final part = Uint8List.sublistView(bytes, 0, cut);
        _onlyFormatException('$file coupé à $cut', () => decodeFit(part));
        _onlyFormatException('$file coupé à $cut', () => parseFit(part));
      }
      for (final copy in _flips(bytes, 150)) {
        _onlyFormatException('$file corrompu', () => parseFit(copy));
      }
      for (final copy in _flips(bytes, 300, zeroCrc: true)) {
        _onlyFormatException('$file corrompu sans CRC', () => decodeFit(copy));
        _onlyFormatException('$file corrompu sans CRC', () => parseFit(copy));
      }
    });
  }

  for (final file in ['emulateur_1km.gpx', 'course_boucle_5km.tcx']) {
    test('$file tronqué ou corrompu', () {
      final bytes = fixtureBytes(file);
      final isGpx = file.endsWith('.gpx');
      Activity read(Uint8List b) => isGpx
          ? parseGpx(utf8.decode(b, allowMalformed: true))
          : parseTcx(utf8.decode(b, allowMalformed: true));
      for (final cut in _cuts(bytes.length)) {
        final part = Uint8List.sublistView(bytes, 0, cut);
        _onlyFormatException(
          '$file coupé à $cut',
          () => parseXml(utf8.decode(part, allowMalformed: true)),
        );
        _onlyFormatException('$file coupé à $cut', () => read(part));
      }
      for (final copy in _flips(bytes, isGpx ? 150 : 30)) {
        _onlyFormatException(
          '$file corrompu',
          () => parseXml(utf8.decode(copy, allowMalformed: true)),
        );
        _onlyFormatException('$file corrompu', () => read(copy));
      }
    });
  }

  test('.gz tronqués ou corrompus', () {
    for (final name in ['12000000002.tcx.gz', '12000000003.fit.gz']) {
      final path = 'test/fixtures/archive_strava/activities/$name';
      final bytes = File(path).readAsBytesSync();
      for (final cut in _cuts(bytes.length).where((c) => c % 7 == 0)) {
        _onlyFormatException('$name coupé à $cut', () {
          parseActivityFile(name, Uint8List.sublistView(bytes, 0, cut));
        });
      }
      for (final copy in _flips(bytes, 20)) {
        _onlyFormatException('$name corrompu', () => parseActivityFile(name, copy));
      }
    }
  });

  test('activities.csv tronqué', () {
    final text = fixtureText('archive_strava/activities.csv');
    for (final cut in _cuts(text.length)) {
      _onlyFormatException(
        'CSV coupé à $cut',
        () => parseStravaActivitiesCsv(text.substring(0, cut)),
      );
    }
  });

  test('textes quelconques en GPX, TCX et FIT', () {
    for (final junk in ['', ' ', '<', '<<>>', '<?xml', '<a><b></a>', '&amp;', '\u0000\u0001']) {
      _onlyFormatException('GPX « $junk »', () => parseGpx(junk));
      _onlyFormatException('TCX « $junk »', () => parseTcx(junk));
      _onlyFormatException('FIT « $junk »', () => parseFit(Uint8List.fromList(utf8.encode(junk))));
    }
  });
}
