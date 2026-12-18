import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/journal.dart';
import 'package:sillage/record/permissions.dart';
import 'package:sillage/ui/app.dart';
import 'package:sillage/ui/services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_record.dart';

void main() {
  late Directory dir;
  late SillageStore store;
  late AppServices services;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_shell_');
    // Sans isolat : les requêtes aboutissent dans l'horloge simulée des tests de widgets.
    store = await SillageStore.open(dir, factory: databaseFactoryFfiNoIsolate);
    services = AppServices.create(store, location: FakeLocation(), permissions: FakePermissions());
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(SillageApp(services: services, mapTiles: false));
    // Lecture des réglages (base) et des autorisations au démarrage de l'onglet Enregistrer.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  testWidgets('la coquille montre trois onglets, les réglages sont accessibles depuis chacun', (
    tester,
  ) async {
    await show(tester);

    // Trois onglets, dans cet ordre ; Activités est ouvert au départ.
    final tabs = tester.widgetList<NavigationDestination>(find.byType(NavigationDestination));
    expect([for (final tab in tabs) tab.label], ['Activités', 'Enregistrer', 'Progrès']);
    expect(find.text('Aucune activité'), findsOneWidget);
    expect(find.text('Départ'), findsNothing);

    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Départ'), findsOneWidget);

    await tester.tap(find.text('Progrès'));
    await tester.pumpAndSettle();
    expect(find.text("Rien à mesurer pour l'instant"), findsOneWidget);

    for (final tab in ['Activités', 'Enregistrer', 'Progrès']) {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Réglages'));
      await tester.pumpAndSettle();
      expect(find.text('Pause automatique'), findsOneWidget, reason: tab);
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('pendant une sortie, la barre d’onglets laisse sa place, puis revient', (
    tester,
  ) async {
    (services.permissions as FakePermissions).current = LocationAccess.granted;
    await show(tester);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('Départ'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('Terminer'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.runAsync(services.recorder.discard);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('en paysage, Départ puis Pause et Terminer se voient sans défiler', (tester) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    (services.permissions as FakePermissions).current = LocationAccess.granted;
    await show(tester);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Départ').hitTestable());
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('Pause').hitTestable(), findsOneWidget);
    expect(find.text('Terminer').hitTestable(), findsOneWidget);
    await tester.runAsync(services.recorder.discard);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('sortie interrompue : ouverture sur Enregistrer, qui propose de la reprendre', (
    tester,
  ) async {
    RecordingJournal.create(
      services.recorder.journalFile,
      JournalHeader(sport: Sport.run, autoPause: true, startedAt: DateTime.utc(2026, 12, 18, 10)),
    ).close();
    await show(tester);
    expect(find.text('Reprendre la sortie interrompue'), findsOneWidget);
    expect(find.text('Aucune activité'), findsNothing);
    expect(find.byTooltip('Réglages'), findsOneWidget);
  });

  testWidgets('le thème sombre se construit', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await show(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
