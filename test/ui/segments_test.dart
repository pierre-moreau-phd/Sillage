import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/segments/segment_detail_screen.dart';
import 'package:sillage/ui/segments/segments_screen.dart';
import 'package:sillage/ui/shell.dart';

import '../support/fake_ui.dart';

/// Course en ligne droite vers l'est à [speed] m/s, un point par seconde pendant 150 s.
Activity _line(String name, DateTime start, double speed) => Activity(
  id: newId(),
  sport: Sport.run,
  name: name,
  start: start,
  points: [
    for (var i = 0; i <= 150; i++)
      TrackPoint(
        time: start.add(Duration(seconds: i)),
        lat: 48.834,
        lon: 2.44 + i * speed / (111320 * math.cos(48.834 * math.pi / 180)),
        accuracy: 4,
      ),
  ],
  source: ActivitySource.record,
);

void main() {
  late UiHarness h;

  setUp(() async => h = await UiHarness.open());
  tearDown(() => h.close());

  /// Trois passages sur la même ligne (3, 4 et 2,5 m/s) ; segment de 240 m pris sur le premier.
  Future<String> addSegment() async {
    final activities = h.services.activities;
    final first = _line('Moyenne', DateTime.utc(2026, 11, 2, 8), 3);
    await activities.save(first);
    await activities.save(_line('Rapide', DateTime.utc(2026, 11, 9, 8), 4));
    await activities.save(_line('Lente', DateTime.utc(2026, 11, 16, 8), 2.5));
    final stored = (await activities.load(first.id))!;
    return (await h.services.segments.create(stored, 10, 90, 'Allée')).id;
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(h.app(screen));
    await settle(tester);
  }

  testWidgets('liste vide, puis le segment avec ses passages et son meilleur temps', (
    tester,
  ) async {
    await show(tester, const SegmentsScreen(mapTiles: false));
    expect(find.text('Aucun segment'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await addSegment();
    await show(tester, const SegmentsScreen(mapTiles: false));
    expect(find.text('Allée'), findsOneWidget);
    expect(find.textContaining('3 passages'), findsOneWidget);
    // 240 m à 4 m/s : une minute.
    expect(find.text('1:00').evaluate().length + find.text('0:59').evaluate().length, 1);
  });

  testWidgets('détail : classement du plus rapide au plus lent, renommer, supprimer', (
    tester,
  ) async {
    final id = await addSegment();
    await show(tester, SegmentDetailScreen(segmentId: id, mapTiles: false));
    expect(find.text('Classement'), findsOneWidget);
    expect(find.textContaining('Course · 0,24 km · 3 passages'), findsOneWidget);
    double y(String name) => tester.getTopLeft(find.textContaining(name)).dy;
    expect(y('Rapide'), lessThan(y('Moyenne')));
    expect(y('Moyenne'), lessThan(y('Lente')));
    // Allure = longueur / temps : 4 m/s donne 4:10 /km.
    expect(find.text('4:10 /km'), findsOneWidget);

    await tester.tap(find.byTooltip('Actions')); // essai S4, m5
    await tester.pumpAndSettle();
    await tester.tap(find.text('Renommer').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Allée des tilleuls');
    await tester.tap(find.widgetWithText(TextButton, 'Renommer'));
    await settle(tester);
    expect(find.text('Allée des tilleuls'), findsOneWidget);
    expect((await h.services.segments.get(id))!.name, 'Allée des tilleuls');

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer ce segment ?'), findsOneWidget);
    expect(find.textContaining('ses 3 passages seront effacés'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Supprimer'));
    await settle(tester);
    expect(await h.services.segments.get(id), isNull);
    expect((await h.services.activities.list()).length, 3);
  });

  testWidgets('depuis le détail d’une activité, un passage ouvre l’écran du segment', (
    tester,
  ) async {
    await addSegment();
    await show(tester, const Shell(initialTab: Shell.activities, mapTiles: false));
    await tester.tap(find.text('Rapide'));
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Allée'), 200);
    await tester.tap(find.text('Allée'));
    await settle(tester);
    expect(find.byType(SegmentDetailScreen), findsOneWidget);
    expect(find.text('Classement'), findsOneWidget);
  });
}
