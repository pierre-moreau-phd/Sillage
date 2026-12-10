// Écran Enregistrer face à l'inconnu (S5) : vitesse sans points, réglages illisibles.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/recorder_service.dart';
import 'package:sillage/ui/l10n/app_text.dart';
import 'package:sillage/ui/record/record_screen.dart';
import 'package:sillage/ui/tokens.dart';

import '../support/fake_record.dart';
import '../support/record_screen_support.dart';

void main() {
  late Directory dir;
  late FakeLocation location;
  late FakePermissions permissions;
  late SettingsRepository settings;
  late RecorderService recorder;
  late List<Activity> saved;
  late List<String> savedNames;
  final t = lookupAppText(const Locale('fr'));

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sillage_ui_');
    location = FakeLocation();
    permissions = FakePermissions();
    settings = SettingsRepository(MemoryKeyValueStore());
    recorder = newRecorder(location, dir);
    saved = [];
    savedNames = [];
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: sillageTheme(Brightness.light),
        locale: const Locale('fr'),
        supportedLocales: AppText.supportedLocales,
        localizationsDelegates: AppText.localizationsDelegates,
        home: RecordScreen(
          recorder: recorder,
          settings: settings,
          permissions: permissions,
          location: location,
          save: (a, {autoPause}) async => saved.add(a),
          onSaved: savedNames.add,
          mapTiles: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Pousse un point GPS d'enregistrement.
  Future<void> send(WidgetTester tester, TrackPoint p) async {
    location.recordingController.add(p);
    await tester.pump();
  }

  testWidgets('vélo sans déplacement : vitesse « – », jamais « 0,0 km/h » (relecture S4 4.1)', (
    tester,
  ) async {
    await settings.setLastSport(Sport.ride);
    await show(tester);
    await tester.tap(find.text('Départ'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Vitesse'), findsOneWidget);
    final zero = find.text('0,0 km/h', findRichText: true);
    final dash = find.text('– km/h', findRichText: true);
    expect(zero, findsNothing);
    expect(dash, findsOneWidget);
    await send(tester, testPoint(0, 0));
    expect(zero, findsNothing);
    await tester.longPress(find.text('Terminer'));
    await pumpFrames(tester);
    expect(find.text('Sortie terminée'), findsOneWidget);
    expect(zero, findsNothing);
    expect(dash, findsWidgets);
  });

  testWidgets('réglages illisibles au lancement : écran Avant, pas de chargement sans fin', (
    tester,
  ) async {
    // Relecture S4 1.4 : une erreur dans _init laissait l'onglet tourner pour toujours.
    settings = SettingsRepository(_BrokenStore());
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previous);
    await show(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(t.recordStart), findsOneWidget);
    expect(errors, hasLength(1));
  });
}

/// Stockage des réglages qui échoue à la lecture.
class _BrokenStore extends MemoryKeyValueStore {
  @override
  Future<String?> read(String key) async => throw const FileSystemException('illisible');
}
