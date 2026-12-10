import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'data/backup.dart';
import 'dev_import.dart';
import 'ui/app.dart';
import 'ui/l10n/app_text.dart';
import 'ui/rescue_app.dart';
import 'ui/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _start();
}

/// Ouvre les données et lance Sillage ; si elles ne s'ouvrent pas, écran de secours (restaurer
/// une sauvegarde), puis nouvel essai après la restauration.
Future<void> _start() async {
  final t = lookupAppText(const Locale('fr'));
  final AppServices services;
  try {
    services = await AppServices.open(t);
  } on Object catch (e) {
    final root = await getApplicationDocumentsDirectory();
    runApp(
      RescueApp(
        error: e,
        restore: (File file) async {
          final info = await BackupService.restoreClosed(root, file, databaseFactory);
          await _start();
          return info;
        },
      ),
    );
    return;
  }
  await runDevImport(services, t); // sans effet hors construction de développement
  runApp(SillageApp(services: services));
}
