import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/store.dart';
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

  testWidgets('la coquille montre trois onglets et ouvre les réglages depuis Progrès', (
    tester,
  ) async {
    await show(tester);

    // Trois onglets ; Enregistrer est ouvert au départ, prêt pour le Départ.
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.text('Départ'), findsOneWidget);

    await tester.tap(find.text('Activités'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune activité'), findsOneWidget);

    await tester.tap(find.text('Progrès'));
    await tester.pumpAndSettle();
    expect(find.text("Rien à mesurer pour l'instant"), findsOneWidget);

    await tester.tap(find.byTooltip('Réglages'));
    await tester.pumpAndSettle();
    expect(find.text('Les réglages arrivent bientôt.'), findsOneWidget);
  });

  testWidgets('le thème sombre se construit', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await show(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
