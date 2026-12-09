import 'package:flutter/material.dart';

import 'ui/app.dart';
import 'ui/l10n/app_text.dart';
import 'ui/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await AppServices.open(lookupAppText(const Locale('fr')));
  runApp(SillageApp(services: services));
}
