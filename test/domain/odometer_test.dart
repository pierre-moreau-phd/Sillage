import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import '../../tool/parcours/fit_writer.dart' as writer;
import 'helpers.dart';

/// FIT d'une course : [lead] secondes sans position à [leadSpeed] m/s, puis [seconds] localisées à
/// 2,5 m/s d'après la montre et 2,4 d'après le GPS. [odometer] change la distance écrite (cm).
Uint8List _fit({
  int lead = 80,
  double leadSpeed = 2.5,
  int seconds = 600,
  int? Function(int t, int cm)? odometer,
}) {
  final w = writer.FitWriter();
  final ts = writer.fitSeconds(t0);
  w
    ..define(0, 20, const [
      (253, 4, writer.FitBase.uint32),
      (0, 4, writer.FitBase.sint32),
      (1, 4, writer.FitBase.sint32),
      (5, 4, writer.FitBase.uint32),
    ])
    ..define(1, 18, const [(5, 1, writer.FitBase.enum_), (9, 4, writer.FitBase.uint32)]);
  var cm = 0;
  for (var t = 0; t <= lead + seconds; t++) {
    if (t > 0) cm += ((t <= lead ? leadSpeed : 2.5) * 100).round();
    final located = t >= lead;
    w.write(0, [
      ts + t,
      located ? writer.semicircles(lat0) : 0x7FFFFFFF,
      located ? writer.semicircles(lon0 + eastDegrees((t - lead) * 2.4)) : 0x7FFFFFFF,
      (odometer == null ? cm : odometer(t, cm)) ?? 0xFFFFFFFF,
    ]);
  }
  w.write(1, [1, cm]);
  return w.finish();
}

void main() {
  test('FIT : distance, temps et allure de la montre, départ avant le signal compris', () {
    final a = parseFit(_fit());
    expect(a.points.first.odometer, 200);
    expect(a.watch!.leadSeconds, 80);
    final s = computeStats(a);
    expect(s.distance, 1700); // 680 s à 2,5 m/s ; le GPS seul en voit 1440
    expect((s.elapsed, s.moving), (680, 680));
    expect(s.avgSpeed, 2.5);
    expect([for (final k in s.splits) (k.meters, k.seconds.round())], [(1000, 400), (700, 280)]);
    expect(s.bestEfforts[1000], closeTo(400, 0.01));
  });

  test('un meilleur temps peut commencer avant le signal GPS', () {
    // 1 700 m en tout, dont 1 500 localisés : le mile (1 609 m) n'existe qu'avec le début.
    expect(computeStats(parseFit(_fit())).bestEfforts[1609], closeTo(643.6, 0.5));
    final gps = parseFit(_fit(odometer: (_, _) => null));
    expect(computeStats(gps).bestEfforts.keys, isNot(contains(1609)));
  });

  test('attente du signal sans bouger : temps total, pas de déplacement', () {
    final s = computeStats(parseFit(_fit(leadSpeed: 0)));
    expect((s.distance, s.elapsed, s.moving), (1500, 680, 600));
  });

  test('distance qui bondit à l’arrivée du signal : rendue au départ, pas de faux record', () {
    final a = parseFit(_fit(odometer: (t, cm) => t < 84 ? cm - 7000 : cm));
    expect(a.points.first.odometer, 210); // 84 s à 2,5 m/s
    expect(a.watch!.leadSeconds, 84);
    final s = computeStats(a);
    expect((s.distance, s.elapsed), (1700, 680));
    expect(s.maxSpeed, closeTo(2.5, 0.01));
    expect(s.bestEfforts[400], closeTo(160, 0.1));
  });

  test('distance trouée ou qui repart de zéro : celle du GPS, sans rien avant', () {
    for (final odometer in <int? Function(int, int)>[
      (t, cm) => t == 300 ? null : cm,
      (t, cm) => t < 300 ? cm : cm - 60000,
    ]) {
      final a = parseFit(_fit(odometer: odometer));
      expect(a.points.every((p) => p.odometer == null), isTrue);
      expect(a.watch!.leadSeconds, 0);
      final s = computeStats(a);
      expect(s.distance, closeTo(1440, 1));
      expect(s.elapsed, 600);
    }
  });

  List<TrackPoint> measured(List<TrackPoint> track, double Function(int i) meters) => [
    for (final (i, p) in track.indexed)
      TrackPoint(time: p.time, lat: p.lat, lon: p.lon, hr: p.hr, odometer: meters(i)),
  ];

  test('pause : les derniers mètres de la montre comptent, pas le déplacement ni le temps', () {
    final track = eastTrack(200, (_) => 2.5);
    final points = [...track.take(101), ...track.skip(161)];
    final a = activityOf(
      measured(points, (i) => i <= 100 ? i * 2.5 : 251 + (i - 101) * 2.5),
      pauses: [TimeRange(points[100].time, points[101].time)],
    );
    final s = computeStats(a);
    expect(s.distance, points.last.odometer ?? 251 + 39 * 2.5);
    expect(s.moving, closeTo(139, 0.01));
  });

  test('analyse : moitiés et allure à plat sur la distance affichée', () {
    final a = parseFit(_fit(seconds: 1400));
    final i = computeInsights(a), s = computeStats(a);
    expect(i.halves!.$1, closeTo(2.5, 0.01));
    expect(i.halves!.$2, closeTo(2.5, 0.01));
    expect(i.speedRange!.$1, lessThan(2.5));
    expect(i.speeds.length, a.points.length);
    expect(s.distance, 3700);
  });

  test('l’analyse tient même si le signal arrive après la moitié du parcours', () {
    final i = computeInsights(parseFit(_fit(lead: 1000, seconds: 100)));
    expect(i.halves!.$1, closeTo(2.5, 0.01));
    expect(i.halves!.$2, closeTo(2.5, 0.01));
    final s = computeStats(parseFit(_fit(lead: 1000, seconds: 100)));
    expect([for (final k in s.splits) k.seconds.round()], [400, 400, 300]);
  });

  test('dénivelé : celui de Garmin s’il est connu, sinon calculé', () {
    final hill = activityOf(eastTrack(400, (_) => 2.5, ele: (m) => 50 + m / 20));
    final own = computeStats(hill);
    expect(own.elevationGain, closeTo(50, 4));
    final garmin = computeStats(hill.copyWith(watch: const WatchData(ascent: 61, descent: 2)));
    expect((garmin.elevationGain, garmin.elevationLoss), (61, 2));
    expect(garmin, own.withElevation(gain: 61, loss: 2));
    expect(own.withElevation(), own);
  });

  test('égalité et JSON : départ avant le signal et version de lecture gardés', () {
    const w = WatchData(calories: 3, ascent: 0, leadSeconds: 83, reader: watchReaderVersion);
    expect(WatchData.fromJson(w.toJson()), w);
    expect(w.copyWith(leadSeconds: 1), isNot(w));
  });
}
