import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

ActivitySummary _outing(String id, DateTime start, {double km = 5, double? gain = 10}) =>
    ActivitySummary(
      id: id,
      sport: Sport.run,
      name: id,
      start: start,
      distance: km * 1000,
      moving: km * 360,
      elevationGain: gain,
      avgSpeed: 1000 / 360,
    );

TrendPoint _point(
  String id, {
  double km = 5,
  double speed = 3,
  int? hr,
  double? load,
  DateTime? at,
}) => TrendPoint(
  id: id,
  sport: Sport.run,
  start: at ?? DateTime(2026, 12, 1),
  distance: km * 1000,
  avgSpeed: speed,
  avgHr: hr,
  trainingLoad: load,
);

void main() {
  final now = DateTime(2026, 12, 18, 12); // vendredi

  test('mois : douze mois civils, les vides à zéro', () {
    final months = monthlyTotals([
      _outing('a', DateTime(2026, 12, 1)),
      _outing('b', DateTime(2026, 11, 30, 23)),
      _outing('c', DateTime(2025, 12, 31)), // avant janvier : hors des douze mois
    ], now: now);
    expect(months, hasLength(12));
    expect(months.first.start, DateTime(2026));
    expect(months.last.distance, 5000);
    expect(months[10].count, 1);
    expect(months[9].elevationGain, isNull);
  });

  test('bilan : 28 jours, année, tout, extrêmes', () {
    final o = overviewOf([
      _outing('vieux', DateTime(2025, 6, 1), km: 20, gain: null),
      _outing('long', DateTime(2026, 3, 1), km: 12, gain: 40),
      _outing('récent', DateTime(2026, 12, 16), km: 5, gain: 80),
    ], now: now);
    expect(o.recent.count, 1);
    expect(o.year.distance, 17000);
    expect(o.all.count, 3);
    expect(o.all.elevationPartial, isTrue);
    expect(o.farthest!.id, 'vieux');
    expect(o.highest!.id, 'récent');
  });

  test('semaines d’affilée : la semaine en cours vide ne casse pas la suite', () {
    final weeks = [DateTime(2026, 12, 9), DateTime(2026, 12, 2), DateTime(2026, 11, 18)];
    int streak(List<DateTime> days) =>
        overviewOf([for (final d in days) _outing('$d', d)], now: now).weekStreak;
    expect(streak(weeks), 2); // semaine du 23 novembre vide
    expect(streak([...weeks, DateTime(2026, 12, 16)]), 3);
    expect(streak([DateTime(2026, 11, 18)]), 0);
    expect(streak(const []), 0);
  });

  test('comparaison aux sorties de distance proche', () {
    final me = _point('moi', speed: 3);
    final c = compareToSimilar(me, [
      me,
      _point('rapide', km: 5.4, speed: 3.5, hr: 150),
      _point('lente', km: 4.6, speed: 2.5),
      _point('longue', km: 10, speed: 4),
    ])!;
    expect((c.rank, c.others), (2, 2));
    expect(c.meanSpeed, 3);
    expect(c.meanHr, 150);
    expect(compareToSimilar(me, [me]), isNull);
  });

  test('mètres par battement, et charge par semaine', () {
    expect(_point('a', hr: 150).metersPerBeat, closeTo(1.2, 1e-9));
    expect(_point('a').metersPerBeat, isNull);
    final loads = weeklyLoads([
      _point('a', load: 40, at: DateTime(2026, 12, 14)),
      _point('b', load: 30, at: DateTime(2026, 12, 18)),
      _point('c', at: DateTime(2026, 12, 8)),
    ], now: now);
    expect(loads, hasLength(12));
    expect(loads.last, (DateTime(2026, 12, 14), 70.0));
    expect(loads[10].$2, 0);
  });
}
