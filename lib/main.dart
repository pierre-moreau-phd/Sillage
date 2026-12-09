import 'package:flutter/material.dart';

import 'dev_import.dart';
import 'ui/app.dart';
import 'ui/l10n/app_text.dart';
import 'ui/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final t = lookupAppText(const Locale('fr'));
  final services = await AppServices.open(t);
  await runDevImport(services, t); // sans effet hors construction de développement
  runApp(SillageApp(services: services));
}
