// Base qui ne s'ouvre plus (relecture S4 5.3) : restauration de secours base fermée, la base
// illisible gardée à part ; écran de secours.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/backup.dart';
import 'package:sillage/data/migrations.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/ui/error_text.dart';
import 'package:sillage/ui/l10n/app_text.dart';
import 'package:sillage/ui/rescue_app.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_files.dart';
import '../support/fake_ui.dart';

void main() {
  test('base abîmée : ouverture impossible, puis restaurée base fermée', () async {
    // Une sauvegarde d'une activité, faite ailleurs.
    final source = await openTestStore();
    final settings = SettingsRepository(SqlKeyValueStore(source));
    await ActivityRepository(source, settings).save(sampleActivity());
    final out = await Directory.systemTemp.createTemp('secours_fichier_');
    addTearDown(() => out.delete(recursive: true));
    final backup = File('${out.path}/secours.sillage');
    await BackupService(source).export(backup);
    await closeTestStore(source);

    final root = await Directory.systemTemp.createTemp('secours_');
    addTearDown(() => root.delete(recursive: true));
    File('${root.path}/${SillageStore.databaseName}').writeAsStringSync('pas une base SQLite');
    await expectLater(SillageStore.open(root, factory: databaseFactoryFfi), throwsA(anything));

    final info = await BackupService.restoreClosed(root, backup, databaseFactoryFfi);
    expect(info.activities, 1);
    final store = await SillageStore.open(root, factory: databaseFactoryFfi);
    final restored = ActivityRepository(store, SettingsRepository(SqlKeyValueStore(store)));
    expect(await restored.count(), 1);
    await store.close();
    final kept = root.listSync().whereType<File>().where((f) => f.path.contains('.illisible-'));
    expect(kept.single.readAsStringSync(), 'pas une base SQLite');
  });

  test('base d’une version plus récente : NewerDataException, raison traduite (6.1)', () async {
    final root = await Directory.systemTemp.createTemp('secours_futur_');
    addTearDown(() => root.delete(recursive: true));
    final db = await databaseFactoryFfi.openDatabase('${root.path}/${SillageStore.databaseName}');
    await db.execute('PRAGMA user_version = ${schemaVersion + 1}');
    await db.close();
    await expectLater(
      SillageStore.open(root, factory: databaseFactoryFfi),
      throwsA(isA<NewerDataException>().having((e) => e.found, 'found', schemaVersion + 1)),
    );
    final t = lookupAppText(const Locale('fr'));
    expect(
      errorText(t, NewerDataException(schemaVersion + 1, schemaVersion)),
      "données d'une version plus récente de Sillage : mets l'application à jour",
    );
  });

  testWidgets('écran de secours : message, puis Restaurer avec le fichier choisi', (tester) async {
    final files = FakeFileActions(Directory.systemTemp);
    final picked = File('${Directory.systemTemp.path}/choisie.sillage');
    final restored = <File>[];
    await tester.pumpWidget(
      RescueApp(
        error: const FileSystemException('base illisible'),
        files: files,
        restore: (file) async {
          restored.add(file);
          throw const BackupException(BackupError.notBackup);
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Données illisibles'), findsOneWidget);
    expect(find.textContaining('Rien n\'a été effacé'), findsOneWidget);
    // Raison traduite, pas le message brut de l'exception (relecture S4 6.1).
    expect(
      find.text('Raison : fichier ou stockage inaccessible (téléphone plein ?)'),
      findsOneWidget,
    );
    expect(find.textContaining('base illisible'), findsNothing);
    files.pick = picked;
    await tester.tap(find.text('Restaurer une sauvegarde'));
    await tester.pumpAndSettle();
    expect(restored, [picked]);
    expect(
      find.text("Sauvegarde refusée : ce fichier n'est pas une sauvegarde Sillage lisible"),
      findsOneWidget,
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
