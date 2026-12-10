// Totaux de « Cette semaine » relus au passage de minuit et au retour au premier plan
// (relecture S4 5.11 : rouverte un lundi, la liste montrait encore la semaine passée).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/ui/activities/activities_screen.dart';
import 'package:sillage/ui/services.dart';

import '../domain/helpers.dart';
import 'activities_support.dart';

void main() {
  late Directory dir;
  late AppServices services;
  // Dimanche 8 novembre 2026, heure locale ; la sortie est du même jour.
  var clock = DateTime(2026, 11, 8, 23, 59, 30);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_week_');
    services = await openActivityServices(dir);
    clock = DateTime(2026, 11, 8, 23, 59, 30);
  });
  tearDown(() async {
    await services.store.close();
    await dir.delete(recursive: true);
  });

  Future<void> show(WidgetTester tester) async {
    final sunday = DateTime(2026, 11, 8, 10).toUtc();
    await tester.runAsync(
      () => services.activities.save(activityOf(eastTrack(600, (_) => 3, start: sunday))),
    );
    await tester.pumpWidget(
      activityApp(services, ActivitiesScreen(mapTiles: false, clock: () => clock)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cette semaine · 1 sortie'), findsOneWidget);
  }

  testWidgets('passage de minuit, application ouverte : nouvelle semaine', (tester) async {
    await show(tester);
    clock = DateTime(2026, 11, 9, 0, 0, 1); // lundi
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Cette semaine · Aucune sortie'), findsOneWidget);
  });

  testWidgets('retour au premier plan un autre jour : nouvelle semaine', (tester) async {
    clock = DateTime(2026, 11, 8, 20);
    await show(tester);
    void go(List<AppLifecycleState> states) {
      for (final state in states) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    go([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
    clock = DateTime(2026, 11, 9, 8); // lundi matin, minuteur pas encore échu
    go([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump();
    expect(find.text('Cette semaine · Aucune sortie'), findsOneWidget);
  });
}
