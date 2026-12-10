// Actions lancées sans attendre (relecture S4 5.6) : un échec devient un message traduit,
// « Action impossible : <raison> », au lieu de se perdre dans un futur non attendu.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/ui/activities/activities_screen.dart';
import 'package:sillage/ui/screens/settings_screen.dart';
import 'package:sillage/ui/services.dart';

import 'activities_support.dart';

const _failure = 'Action impossible : fichier ou stockage inaccessible (téléphone plein ?)';

void main() {
  late Directory dir;
  late AppServices services;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_actions_');
    services = await openActivityServices(
      dir,
      settingsStore: _FailingWrites(),
      activities: _FailingActivities.new,
    );
  });
  tearDown(() async {
    await services.store.close();
    await dir.delete(recursive: true);
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(activityApp(services, screen));
    await tester.pumpAndSettle();
  }

  Future<void> menu(WidgetTester tester, String action) async {
    await tester.tap(find.byTooltip('Actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Réglages : pause automatique pas enregistrée → message', (tester) async {
    await show(tester, const SettingsScreen());
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text(_failure), findsOneWidget);
  });

  testWidgets('Détail : renommer en échec → message', (tester) async {
    await tester.runAsync(
      () => services.activities.save(fixtureActivity('emulateur_1km.gpx', 'Essai')),
    );
    await show(tester, const ActivitiesScreen(mapTiles: false));
    await tester.tap(find.text('Essai'));
    await tester.pumpAndSettle();
    await menu(tester, 'Renommer');
    await tester.enterText(find.byType(TextField), 'Autre nom');
    await tester.tap(find.text('Renommer').last);
    await tester.pumpAndSettle();
    expect(find.text(_failure), findsOneWidget);
  });

  testWidgets('Détail : supprimer en échec → message sur la liste, sortie gardée', (tester) async {
    await tester.runAsync(
      () => services.activities.save(fixtureActivity('emulateur_1km.gpx', 'Essai')),
    );
    await show(tester, const ActivitiesScreen(mapTiles: false));
    await tester.tap(find.text('Essai'));
    await tester.pumpAndSettle();
    await menu(tester, 'Supprimer');
    await tester.tap(find.text('Supprimer').last);
    await tester.pumpAndSettle();
    expect(find.text(_failure), findsOneWidget);
    expect(find.text('Essai'), findsOneWidget); // retour à la liste, la sortie y est encore
  });
}

/// Réglages lisibles, mais aucune écriture n'aboutit (disque plein).
class _FailingWrites extends MemoryKeyValueStore {
  @override
  Future<void> write(String key, String value) async => throw const FileSystemException('plein');
}

/// Dépôt dont le renommage et la suppression échouent (disque plein).
class _FailingActivities extends ActivityRepository {
  _FailingActivities(super.store, super.settings) : super(worker: runInline);

  @override
  Future<void> rename(String id, String name) async => throw const FileSystemException('plein');

  @override
  Future<void> delete(String id) async => throw const FileSystemException('plein');
}
