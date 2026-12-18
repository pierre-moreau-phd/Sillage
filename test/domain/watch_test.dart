import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/domain/src/fit_decoder.dart';
import 'package:sillage/domain/src/fit_watch.dart';

import '../../tool/parcours/fit_writer.dart' as writer;
import 'helpers.dart';

/// FIT de cinq points avec cadence et puissance, et une séance du sport FIT [sport].
Uint8List _fit(int sport) {
  final w = writer.FitWriter();
  final ts = writer.fitSeconds(t0);
  w.define(0, 20, const [
    (253, 4, writer.FitBase.uint32),
    (0, 4, writer.FitBase.sint32),
    (1, 4, writer.FitBase.sint32),
    (4, 1, writer.FitBase.uint8),
    (53, 1, writer.FitBase.uint8),
    (7, 2, writer.FitBase.uint16),
  ]);
  for (var i = 0; i < 5; i++) {
    final at = [ts + i, writer.semicircles(lat0), writer.semicircles(lon0 + eastDegrees(i * 3.0))];
    w.write(0, [
      ...at,
      ...(i == 4 ? const [0, 0, 0] : const [85, 64, 262]),
    ]);
  }
  w
    ..define(1, 18, const [
      (5, 1, writer.FitBase.enum_),
      (8, 4, writer.FitBase.uint32),
      (9, 4, writer.FitBase.uint32),
      (11, 2, writer.FitBase.uint16),
      (24, 1, writer.FitBase.uint8),
      (137, 1, writer.FitBase.uint8),
      (168, 4, writer.FitBase.sint32),
      (89, 2, writer.FitBase.uint16),
      (91, 2, writer.FitBase.uint16),
      (132, 2, writer.FitBase.uint16),
      (134, 2, writer.FitBase.uint16),
    ])
    ..write(1, [sport, 1800500, 501262, 394, 25, 0, 2717291, 757, 2785, 951, 7975]);
  return w.finish();
}

void main() {
  test('FIT : cadence des deux pieds et puissance par point, null à l’arrêt', () {
    final points = parseFit(_fit(1)).points;
    expect(points.first.cadence, 171); // (85 + 64/128) × 2
    expect(points.first.power, 262);
    expect(points.last.cadence, isNull);
    expect(points.last.power, 0); // roue libre : une vraie mesure
  });

  test('FIT : à vélo, la cadence est en tours par minute', () {
    expect(parseFit(_fit(2)).points.first.cadence, 86); // 85,5 arrondi
  });

  test('FIT : chiffres de la montre à la bonne échelle', () {
    final w = parseFit(_fit(1)).watch!;
    expect(w.distance, 5012.62);
    expect(w.timer, 1800.5);
    expect(w.calories, 394);
    expect(w.aerobicEffect, 2.5);
    expect(w.anaerobicEffect, 0); // zéro donné par la montre : connu
    expect(w.trainingLoad, closeTo(41.46, 0.01));
    expect(w.oscillationCm, 7.57);
    expect(w.stanceMs, 278.5);
    expect(w.verticalRatio, 9.51);
    expect(w.strideMeters, 0.7975);
    expect(w.hrZoneSeconds, isEmpty);
  });

  test('FIT sans séance : données vides, rien d’inventé', () {
    expect(readWatchData(const []), const WatchData());
    expect(const WatchData().toJson(), isEmpty);
  });

  test('zones cardio : celles de la séance, sans le temps sous la zone 1', () {
    final lap = FitMessage(216, {
      0: 19,
      2: [1000, 2000, 3000, 0, 0, 0, 0],
      6: [103, 122, 144, 165, 185, 206],
    });
    final session = FitMessage(216, {
      0: 18,
      2: [42067, 134998, 1203953, 675983, 139884, 0, 0],
      6: [103, 122, 144, 165, 185, 206],
    });
    final w = readWatchData([lap, session]);
    expect(w.hrZoneBounds, [103, 122, 144, 165, 185, 206]);
    expect(w.hrZoneSeconds, [134.998, 1203.953, 675.983, 139.884, 0]);
    final back = WatchData.fromJson(jsonDecode(jsonEncode(w.toJson())) as Map<String, Object?>);
    expect(back, w);
    expect(back.copyWith(summary: (vo2max: 49, ascent: null, descent: null)).vo2max, 49);
    expect(back.copyWith(), back);
  });
}
