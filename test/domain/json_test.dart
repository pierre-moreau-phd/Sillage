import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

/// Passe par du vrai texte JSON, comme la base (les nombres entiers reviennent en `int`).
Map<String, Object?> _roundTrip(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  final start = DateTime.utc(2026, 11, 2, 7, 30);

  test('ActivityStats : aller-retour JSON', () {
    const stats = ActivityStats(
      distance: 5000,
      elapsed: 1530.5,
      moving: 1500,
      avgSpeed: 3.3333,
      maxSpeed: 4.1,
      elevationGain: 21,
      elevationLoss: 20.5,
      avgHr: 151,
      maxHr: 172,
      splits: [
        Split(index: 1, meters: 1000, seconds: 301, eleDelta: 2),
        Split(index: 2, meters: 412.5, seconds: 120),
      ],
      bestEfforts: {1000: 290, 5000: 1500},
      elevationProfile: [(0, 50), (2500, 58.5)],
      speedProfile: [(0, 3), (2500, 3.4)],
    );
    expect(ActivityStats.fromJson(_roundTrip(stats.toJson())), stats);
  });

  test('ActivityStats sans altitude ni cardio : aller-retour JSON', () {
    const stats = ActivityStats(distance: 0, elapsed: 0, moving: 0, avgSpeed: 0, maxSpeed: 0);
    expect(ActivityStats.fromJson(_roundTrip(stats.toJson())), stats);
  });

  test('ActivitySummary : aller-retour JSON, départ en UTC', () {
    final summary = ActivitySummary(
      id: '0123456789abcdef',
      sport: Sport.ride,
      name: 'Tour du bois',
      start: start,
      distance: 20000,
      moving: 2880,
      avgSpeed: 6.94,
    );
    final back = ActivitySummary.fromJson(_roundTrip(summary.toJson()));
    expect(back, summary);
    expect(back.start.isUtc, isTrue);
  });

  test('Segment et SegmentEffort : aller-retour JSON', () {
    const segment = Segment(
      id: 'fedcba9876543210',
      name: 'Bord du lac',
      sport: Sport.run,
      path: [(48.8384, 2.4519), (48.8391, 2.4570)],
      length: 800,
    );
    expect(Segment.fromJson(_roundTrip(segment.toJson())), segment);

    final effort = SegmentEffort(
      segmentId: segment.id,
      activityId: '0123456789abcdef',
      startIndex: 120,
      endIndex: 330,
      start: start,
      seconds: 216,
    );
    expect(SegmentEffort.fromJson(_roundTrip(effort.toJson())), effort);
  });

  test('newId : 16 caractères hexadécimaux, différents', () {
    final a = newId();
    expect(a, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(newId(), isNot(a));
  });

  test('HeatGrid : clé et cellule se correspondent', () {
    const grid = HeatGrid(zoom: 16, counts: {});
    final key = HeatGrid.keyOf(33208, 22554, 16);
    expect(grid.cellOf(key), (33208, 22554));
    expect(grid.max, 0);
  });
}
