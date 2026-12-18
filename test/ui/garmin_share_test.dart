import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/garmin/garmin_api.dart';
import 'package:sillage/data/garmin/key_vault.dart';
import 'package:sillage/ui/activities/activities_screen.dart';
import 'package:sillage/ui/screens/settings_screen.dart';
import 'package:sillage/ui/settings/garmin_screen.dart';
import 'package:sillage/ui/share/share_inbox.dart';
import 'package:sillage/ui/shell.dart';

import '../support/fake_files.dart';
import '../support/fake_garmin.dart';
import '../support/fake_ui.dart';

void main() {
  late UiHarness h;
  late FakeGarmin server;
  late MemoryKeyVault vault;

  Future<void> open([String? key]) async {
    server = FakeGarmin(now: DateTime.now);
    vault = MemoryKeyVault(key);
    h = await UiHarness.open(
      garminKey: vault,
      garminApi: GarminApi(client: server.client),
    );
  }

  tearDown(() => h.close());

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(h.app(screen));
    await settle(tester);
  }

  /// Une course de la montre, partie il y a [hours] heures.
  void watchRun(int id, {String name = 'Tour du parc', int hours = 3}) {
    final start = DateTime.now().toUtc().subtract(Duration(hours: hours));
    server.activities.add(summary(id, start, name: name, type: 'running', polyline: true));
    server.files[id] = zipOf('course_portion_b.fit');
  }

  /// Aucun texte de l'écran ne montre la clé.
  void expectKeyHidden(WidgetTester tester) {
    for (final w in tester.widgetList<Text>(find.byType(Text))) {
      expect('${w.data}${w.textSpan?.toPlainText()}', isNot(contains(testKey)));
    }
  }

  testWidgets('Réglages > Garmin : clé refusée non rangée, clé acceptée rangée puis synchro', (
    tester,
  ) async {
    await tester.runAsync(open);
    watchRun(1);
    await show(tester, const SettingsScreen());
    expect(find.text('Ajoute ta clé : les sorties de ta montre arrivent seules'), findsOneWidget);
    await tester.tap(find.text('Garmin'));
    await settle(tester);
    expect(find.byType(GarminScreen), findsOneWidget);
    expect(find.text('Créer ou renouveler la clé'), findsOneWidget);
    expect(find.textContaining('personalApiToken'), findsOneWidget); // marche à suivre dépliée
    final field = find.byKey(const ValueKey('garmin-key'));
    expect(tester.widget<TextField>(field).obscureText, isTrue);

    // Essai S4, m6 : champ vide, aucune clé rangée → pas d'appel, une consigne.
    await tester.tap(find.text('Vérifier'));
    await settle(tester);
    expect(find.text("Colle d'abord ta clé dans le champ."), findsOneWidget);

    await tester.enterText(field, 'mauvaise-cle');
    await tester.tap(find.text('Vérifier'));
    await pumpUntil(tester, find.textContaining('Clé non vérifiée'));
    expect(find.text('Clé non vérifiée : clé refusée ou expirée'), findsOneWidget);
    expect(vault.key, isNull);

    await tester.enterText(field, testKey);
    await tester.tap(find.text('Vérifier'));
    await pumpUntil(tester, find.text('Clé acceptée par Garmin.'));
    expect(vault.key, testKey);
    expect(find.text('Clé rangée dans le coffre du téléphone'), findsOneWidget);
    expect(find.text('Nouvelle clé'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await pumpUntil(tester, find.textContaining('1 sortie ajoutée'));
    expect(find.text("Date d'expiration : à indiquer"), findsOneWidget);
    expectKeyHidden(tester);
    expect(await h.services.activities.count(), 1);

    await tester.tap(find.byTooltip('Retour'));
    await settle(tester);
    expect(find.textContaining('Dernière synchro : '), findsOneWidget);
  });

  testWidgets('Réglages > Garmin : expiration proche signalée, retirer la clé', (tester) async {
    await tester.runAsync(() => open(testKey));
    await h.services.garmin.setKeyExpiry(DateTime.now().add(const Duration(days: 10)));
    await show(tester, const GarminScreen());
    expect(find.textContaining('Expire le '), findsOneWidget);
    expect(find.text('Date indiquée par toi ; touche pour la changer'), findsOneWidget);
    expect(find.textContaining('personalApiToken'), findsOneWidget); // dépliée : moins de 14 jours

    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    expect(find.text('Retirer la clé ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Retirer').last);
    await settle(tester);
    expect(vault.key, isNull);
    expect(find.text('Clé personnelle'), findsOneWidget);
    expect(find.text('Retirer'), findsNothing);
  });

  testWidgets('Réglages > Garmin : importer l’historique, puis dire qu’il est fait', (
    tester,
  ) async {
    await tester.runAsync(() => open(testKey));
    watchRun(1, hours: 24 * 200);
    await show(tester, const GarminScreen());
    expect(find.text('Toutes tes sorties GPS déjà sur Garmin Connect'), findsOneWidget);
    await tester.tap(find.text("Importer tout l'historique"));
    await pumpUntil(tester, find.text('1 sortie Garmin ajoutée'));
    await pumpUntil(tester, find.textContaining('Fait le '));

    await h.services.garmin.status.setHistory(DateTime.now(), left: 12);
    await show(tester, const SizedBox());
    await show(tester, const GarminScreen());
    expect(find.text('Interrompu : il reste 12 sorties'), findsOneWidget);
  });

  testWidgets('tirer la liste des activités : synchro Garmin puis message', (tester) async {
    await tester.runAsync(open);
    await show(tester, const ActivitiesScreen(mapTiles: false));
    await tester.fling(find.byType(Scrollable).first, const Offset(0, 1500), 1000);
    await pumpUntil(tester, find.text('Aucune clé Garmin : ajoute-la dans Réglages > Garmin.'));

    vault.key = testKey;
    watchRun(1, name: 'Sortie de la montre');
    await settle(tester, 300); // fin de l'animation du premier geste
    await tester.fling(find.byType(Scrollable).first, const Offset(0, 1500), 1000);
    await pumpUntil(tester, find.text('1 sortie Garmin ajoutée'));
    await pumpUntil(tester, find.text('Sortie de la montre'));
  });

  testWidgets('à l\'ouverture : synchro en arrière-plan et message discret', (tester) async {
    await tester.runAsync(() => open(testKey));
    watchRun(1);
    watchRun(2, name: 'Vélo du soir', hours: 1);
    server.files[2] = zipOf('velo_aller_retour_20km.fit');
    await show(tester, const Shell(initialTab: Shell.activities, mapTiles: false));
    await pumpUntil(tester, find.text('2 sorties Garmin ajoutées'));
    expect(server.on('/token'), hasLength(1));
  });

  testWidgets('à l\'ouverture sans réseau : l\'application s\'ouvre, l\'état garde l\'erreur', (
    tester,
  ) async {
    await tester.runAsync(() => open(testKey));
    server.script.add(('/token', () => throw const SocketException('Failed host lookup')));
    await show(tester, const Shell(initialTab: Shell.activities, mapTiles: false));
    await pumpUntil(tester, find.byType(ActivitiesScreen));
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    expect(find.byType(SnackBar), findsNothing);
    expect((await h.services.garmin.status.read()).error, GarminError.network);
  });

  testWidgets('fichier partagé : importé, rapport affiché, copie supprimée', (tester) async {
    await tester.runAsync(open);
    await show(tester, const Shell(initialTab: Shell.activities, mapTiles: false));
    final dir = Directory('${h.dir.path}/cache/shared/1')..createSync(recursive: true);
    final copy = File('$fixtures/course_portion_b.fit').copySync('${dir.path}/Course.fit');
    h.share.send([
      SharedFile('Course.fit', file: copy),
      const SharedFile('photo.jpg', error: SharedError.unsupported),
      // Essai S4, M4 et m8 : sauvegarde et archive orientées vers le bon écran.
      const SharedFile('sillage-2026-12-09.sillage', error: SharedError.unsupported),
      const SharedFile('export_strava.zip', error: SharedError.unsupported),
    ]);
    await pumpUntil(tester, find.text('1 sortie importée'));
    expect(find.text('Fichiers reçus'), findsOneWidget);
    expect(find.text('photo.jpg'), findsOneWidget);
    expect(find.text('Pas un fichier GPX, TCX ou FIT : non lu'), findsOneWidget);
    expect(find.textContaining('Réglages > Sauvegarde > Restaurer'), findsOneWidget);
    expect(find.textContaining('Réglages > Importer > Archive'), findsOneWidget);
    expect(copy.existsSync(), isFalse);
    expect(dir.existsSync(), isFalse);
    expect(await h.services.activities.count(), 1);
  });
}
