import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/ui/tokens.dart';

/// Police de l’application dans les tests des écrans : les largeurs, donc les débordements, sont celles
/// du téléphone (la police d'essai de Flutter dessine chaque lettre en carré).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bytes = File('assets/fonts/SpaceGrotesk-Variable.ttf').readAsBytesSync();
  await (FontLoader(sillageFont)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  await testMain();
}
