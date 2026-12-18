import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/backup.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/record/sport_picker.dart';
import 'package:sillage/ui/screens/settings_screen.dart';
import 'package:sillage/ui/settings/backup_screen.dart';
import 'package:sillage/ui/settings/import_screen.dart';
import 'package:sillage/ui/shell.dart';

import '../support/fake_files.dart';
import '../support/fake_ui.dart';

void main() {
  late UiHarness h;

  setUp(() async => h = await UiHarness.open());
  tearDown(() => h.close());

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(h.app(screen));
    await settle(tester);
  }

  testWidgets('Réglages : pause automatique, sport proposé, entrées Import et Sauvegarde', (
    tester,
  ) async {
    await show(tester, const SettingsScreen());
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    await tester.tap(find.text('Pause automatique'));
    await settle(tester);
    expect(await h.services.settings.autoPause(), isFalse);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);

    await tester.tap(find.text('Course'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Randonnée').last);
    await settle(tester);
    expect(await h.services.settings.lastSport(), Sport.hike);

    await tester.tap(find.text('Importer'));
    await settle(tester);
    expect(find.byType(ImportScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Retour'));
    await settle(tester);
    await tester.tap(find.text('Sauvegarde'));
    await settle(tester);
    expect(find.byType(BackupScreen), findsOneWidget);
  });

  testWidgets('le sport choisi dans les Réglages est proposé au départ', (tester) async {
    await show(tester, const Shell(initialTab: Shell.progress, mapTiles: false));
    await tester.tap(find.byTooltip('Réglages'));
    await settle(tester);
    await tester.tap(find.text('Course'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vélo').last);
    await settle(tester);
    await tester.tap(find.byTooltip('Retour'));
    await settle(tester);
    await tester.tap(find.text('Enregistrer'));
    await settle(tester);
    expect(tester.widget<SportPicker>(find.byType(SportPicker)).selected, Sport.ride);
  });

  testWidgets('Import de fichiers : rapport avec importée, doublon et erreur traduite', (
    tester,
  ) async {
    final copy = File('${h.dir.path}/copie.gpx');
    File('$fixtures/emulateur_1km.gpx').copySync(copy.path);
    h.files.picks = [
      File('$fixtures/emulateur_1km.gpx'),
      copy,
      File('$fixtures/tapis_sans_gps.fit'),
      File('$fixtures/README.md'),
    ];
    await show(tester, const ImportScreen());
    await tester.tap(find.text('Fichiers GPX, TCX ou FIT'));
    await pumpUntil(tester, find.text('1 sortie importée'));
    expect(find.text('1 doublon ignoré : déjà dans Sillage'), findsOneWidget);
    expect(find.text('2 fichiers non importés :'), findsOneWidget);
    expect(find.text('tapis_sans_gps.fit'), findsOneWidget);
    expect(find.text('README.md'), findsOneWidget);
    expect(find.textContaining('Refusé : '), findsNWidgets(2));
    // Raison traduite par l'ARB, pas le message du lecteur (relecture S4 6.1).
    expect(find.text('Refusé : pas un fichier GPX, TCX ou FIT'), findsOneWidget);
    expect(h.files.cleanUps, 1);
    final names = (await h.services.activities.list()).map((a) => a.name);
    expect(names, ['Parcours émulateur']);
  });

  testWidgets('Import de l’archive Strava (.zip) : noms et sports du CSV, doublon', (tester) async {
    final archive = Archive();
    final root = Directory('$fixtures/archive_strava');
    for (final f in root.listSync(recursive: true).whereType<File>()) {
      final name = f.path.substring(root.path.length + 1);
      archive.addFile(ArchiveFile.bytes(name, f.readAsBytesSync()));
    }
    h.files.pick = File('${h.dir.path}/export.zip')
      ..writeAsBytesSync(ZipEncoder().encodeBytes(archive));
    await show(tester, const ImportScreen());
    await tester.tap(find.text('Archive de compte Strava (.zip)'));
    await pumpUntil(tester, find.text('3 sorties importées'));
    expect(find.text('1 doublon ignoré : déjà dans Sillage'), findsOneWidget);
    // Essai S4, m7 : la 5e ligne (saisie à la main) est citée avec sa raison.
    expect(find.textContaining('1 fichier non importé'), findsOneWidget);
    expect(find.text('Saisie à la main, sans fichier : rien à importer'), findsOneWidget);
    final all = await h.services.activities.list();
    expect(
      {for (final a in all) a.name: a.sport},
      {
        'Footing émulateur': Sport.run,
        'Boucle du bois': Sport.run,
        'Sortie "longue", aller-retour': Sport.ride,
      },
    );
    // Le dossier d'extraction est supprimé.
    expect(h.files.temp.listSync(), isEmpty);
  });

  testWidgets('Import : un fichier qui n’est pas une archive est refusé clairement', (
    tester,
  ) async {
    h.files.pick = File('$fixtures/README.md');
    await show(tester, const ImportScreen());
    await tester.tap(find.text('Archive de compte Strava (.zip)'));
    await pumpUntil(tester, find.text("Ce fichier n'est pas une archive .zip lisible."));
  });

  testWidgets('Sauvegarde : fichier .sillage créé puis partagé', (tester) async {
    await h.services.activities.save(sampleActivity(start: DateTime.utc(2026, 11, 1)));
    await show(tester, const BackupScreen());
    await tester.tap(find.text('Partager une sauvegarde'));
    await pumpUntil(tester, find.text('Sauvegarde créée : 1 activité.'));
    expect(h.files.shared.single.path, endsWith(backupExtension));
    final info = (await tester.runAsync(() => h.services.backup.inspect(h.files.shared.single)))!;
    expect(info.activities, 1);
  });

  testWidgets('Sauvegarde partagée vers Sillage lui-même (partage sans fin) : écran libre', (
    tester,
  ) async {
    // Essai S4, M4 : les boutons restaient grisés et la barre tournait sans fin.
    h.files.shareHangs = true;
    await show(tester, const BackupScreen());
    await tester.tap(find.text('Partager une sauvegarde'));
    await pumpUntil(tester, find.text('Sauvegarde créée (aucune activité).'));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    final button = tester.widget<OutlinedButton>(
      find.ancestor(
        of: find.text('Partager une sauvegarde'),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('Sauvegarde enregistrée dans un fichier choisi, puis restaurée depuis ce fichier', (
    tester,
  ) async {
    // Essai S4, M3 : « Enregistrer sous » à côté du partage.
    await h.services.activities.save(sampleActivity(start: DateTime.utc(2026, 11, 1)));
    await show(tester, const BackupScreen());
    h.files.saveAccepted = false;
    await tester.tap(find.text('Enregistrer une sauvegarde…'));
    await pumpUntil(tester, find.text('Enregistrement annulé : aucun fichier écrit.'));
    h.files.saveAccepted = true;
    await tester.tap(find.text('Enregistrer une sauvegarde…'));
    await pumpUntil(tester, find.text('Sauvegarde enregistrée : 1 activité.'));
    expect(h.files.saved, hasLength(1));
    final copy = File('${h.dir.path}/copie$backupExtension')
      ..writeAsBytesSync(h.files.saved.single);
    final info = (await tester.runAsync(() => h.services.backup.inspect(copy)))!;
    expect(info.activities, 1);
  });

  group('Restauration', () {
    late File saved;

    /// Sauvegarde de 2 activités, puis une troisième ajoutée après.
    Future<void> prepare(WidgetTester tester) async {
      final activities = h.services.activities;
      await activities.save(sampleActivity(start: DateTime.utc(2026, 11, 1), name: 'A'));
      await activities.save(sampleActivity(start: DateTime.utc(2026, 11, 2), name: 'B'));
      saved = File('${h.dir.path}/essai$backupExtension');
      await tester.runAsync(() => h.services.backup.export(saved));
      await activities.save(sampleActivity(start: DateTime.utc(2026, 11, 3), name: 'C'));
    }

    testWidgets('confirmation explicite : Annuler ne change rien', (tester) async {
      await prepare(tester);
      h.files.pick = saved;
      await show(tester, const BackupScreen());
      await tester.tap(find.text('Restaurer une sauvegarde'));
      await pumpUntil(tester, find.text('Tout remplacer ?'));
      expect(find.textContaining('2 activités'), findsOneWidget);
      expect(find.textContaining('Toutes les données actuelles'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await settle(tester);
      expect(find.text("Restauration annulée : rien n'a changé."), findsOneWidget);
      expect(await h.services.activities.count(), 3);
    });

    testWidgets('double appui : un seul sélecteur de fichiers (relecture S4 5.10)', (tester) async {
      final open = Completer<void>();
      h.files.pickerOpen = open.future;
      await show(tester, const BackupScreen());
      await tester.tap(find.text('Restaurer une sauvegarde'));
      await tester.pump();
      await tester.tap(find.text('Restaurer une sauvegarde'), warnIfMissed: false);
      await tester.pump();
      expect(h.files.pickerOpens, 1);
      open.complete();
      await tester.pumpAndSettle();
      h.files.pickerOpen = null;

      final again = Completer<void>();
      h.files.pickerOpen = again.future;
      await show(tester, const ImportScreen());
      await tester.tap(find.text('Fichiers GPX, TCX ou FIT'));
      await tester.pump();
      await tester.tap(find.text('Fichiers GPX, TCX ou FIT'));
      await tester.pump();
      expect(h.files.pickerOpens, 2);
      again.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('« Tout remplacer » restaure la sauvegarde', (tester) async {
      await prepare(tester);
      h.files.pick = saved;
      final settingsChanges = <void>[];
      final sub = h.services.settings.changes.listen(settingsChanges.add);
      addTearDown(sub.cancel);
      await show(tester, const BackupScreen());
      await tester.tap(find.text('Restaurer une sauvegarde'));
      await pumpUntil(tester, find.text('Tout remplacer ?'));
      await tester.tap(find.text('Tout remplacer'));
      await pumpUntil(tester, find.text('Sauvegarde restaurée : 2 activités.'));
      final names = (await h.services.activities.list()).map((a) => a.name).toSet();
      expect(names, {'A', 'B'});
      // Essai S4, m9 : l'onglet Enregistrer relit le sport de la sauvegarde.
      expect(settingsChanges, isNotEmpty);
    });

    testWidgets('un fichier qui n’est pas une sauvegarde est refusé', (tester) async {
      h.files.pick = File('$fixtures/README.md');
      await show(tester, const BackupScreen());
      // Décision 004 : le fichier .sillage est la seule sauvegarde.
      expect(find.textContaining('Seul le fichier .sillage garde tes sorties'), findsOneWidget);
      await tester.tap(find.text('Restaurer une sauvegarde'));
      await pumpUntil(
        tester,
        find.text("Sauvegarde refusée : ce fichier n'est pas une sauvegarde Sillage lisible"),
      );
      expect(find.text('Tout remplacer ?'), findsNothing);
    });

    testWidgets('tracé manquant : annoncé avant de confirmer (relecture S4 1.8)', (tester) async {
      await prepare(tester);
      final b = (await h.services.activities.list()).firstWhere((a) => a.name == 'B');
      await tester.runAsync(() async {
        h.store.tracks.file(b.id).deleteSync();
        await h.services.backup.export(saved);
      });
      h.files.pick = saved;
      await show(tester, const BackupScreen());
      await tester.tap(find.text('Restaurer une sauvegarde'));
      await pumpUntil(tester, find.text('Tout remplacer ?'));
      expect(find.textContaining('1 tracé manquant : cette activité'), findsOneWidget);
      await tester.tap(find.text('Tout remplacer'));
      await pumpUntil(tester, find.text('Sauvegarde restaurée : 3 activités.'));
      expect(h.store.tracks.file(b.id).existsSync(), isFalse); // détail : « Tracé illisible »
    });
  });
}
