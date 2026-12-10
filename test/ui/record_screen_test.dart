import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/permissions.dart';
import 'package:sillage/record/recorder_service.dart';
import 'package:sillage/ui/l10n/app_text.dart';
import 'package:sillage/ui/record/record_screen.dart';
import 'package:sillage/ui/sport_text.dart';
import 'package:sillage/ui/tokens.dart';

import '../support/fake_domain.dart';
import '../support/fake_record.dart';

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

  testWidgets('Avant : sports (dernier choix), position à autoriser, Départ demande position '
      'puis notifications', (tester) async {
    await settings.setLastSport(Sport.ride);
    await show(tester);
    for (final label in ['Course', 'Vélo', 'Marche', 'Randonnée', 'Départ']) {
      expect(find.text(label), findsOneWidget);
    }
    final ride = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Vélo'));
    expect(ride.selected, isTrue);
    expect(find.text('Position non autorisée'), findsOneWidget);
    expect(location.previewActive, isFalse); // rien demandé, rien écouté avant l'action

    await tester.tap(find.text('Marche'));
    await tester.pump();
    await tester.tap(find.text('Départ'));
    await tester.pump();
    await tester.pump();
    expect(permissions.calls, ['location', 'notifications']);
    expect(recorder.state, RecorderState.recording);
    expect(recorder.sport, Sport.walk);
    expect(await settings.lastSport(), Sport.walk);
    expect(location.recordingActive, isTrue);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Terminer'), findsOneWidget);
    await recorder.discard(); // coupe la veille du GPS muet (minuterie de 20 s)
  });

  testWidgets('Avant : état du GPS d’après l’aperçu (précision en mètres)', (tester) async {
    permissions.current = LocationAccess.granted;
    await show(tester);
    expect(location.previewActive, isTrue);
    expect(find.text('Recherche du GPS…'), findsOneWidget);
    location.previewController.add(testPoint(0, 0, accuracy: 4.4));
    await tester.pump();
    await tester.pump();
    expect(find.text('GPS prêt · précision 4 m'), findsOneWidget);
    location.previewController.add(testPoint(1, 0, accuracy: 38));
    await tester.pump();
    await tester.pump();
    expect(find.text('Signal faible · précision 38 m'), findsOneWidget);

    await tester.tap(find.text('Départ'));
    await tester.pump();
    await tester.pump();
    expect(location.previewActive, isFalse); // aperçu fermé avant le flux du service
    expect(location.recordingActive, isTrue);
    await recorder.discard(); // coupe la veille du GPS muet (minuterie de 20 s)
  });

  testWidgets('position refusée définitivement : message clair, bouton vers les réglages', (
    tester,
  ) async {
    permissions.current = LocationAccess.deniedForever;
    await show(tester);
    expect(find.text('Sillage a besoin de ta position'), findsOneWidget);
    await tester.tap(find.text('Ouvrir les réglages'));
    expect(permissions.calls, ['appSettings']);
    await tester.tap(find.text('Départ'));
    await tester.pump();
    expect(recorder.state, RecorderState.idle);
  });

  testWidgets('refus définitif dans la boîte Android : le retour à l’appli ne l’efface pas', (
    tester,
  ) async {
    // Essai émulateur : après le 2e refus, la relecture au retour (Android ne sait dire que
    // « refusée ») ramenait le message à « Position non autorisée ».
    permissions.afterRequest = LocationAccess.deniedForever;
    await show(tester);
    await tester.tap(find.text('Départ'));
    await tester.pump();
    permissions.current = LocationAccess.denied;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.text('Sillage a besoin de ta position'), findsOneWidget);
    expect(find.text('Ouvrir les réglages'), findsOneWidget);
  });

  testWidgets('notifications refusées : message, l’enregistrement démarre quand même', (
    tester,
  ) async {
    permissions.notifications = false;
    await show(tester);
    await tester.tap(find.text('Départ'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Notifications refusées'), findsOneWidget);
    expect(recorder.state, RecorderState.recording);
    await recorder.discard(); // coupe la veille du GPS muet (minuterie de 20 s)
  });

  testWidgets('Pendant puis Fin : mesures, Terminer par appui long, nom proposé, Enregistrer', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.text('Départ'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Recherche du GPS…'), findsOneWidget);
    for (var i = 0; i <= 100; i++) {
      await send(tester, testPoint(i, i * 3.0));
    }
    expect(find.textContaining('0,30', findRichText: true), findsOneWidget); // 300 m
    expect(find.text('Allure'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('En pause'), findsOneWidget);
    await tester.tap(find.text('Reprendre'));
    await tester.pump();

    await tester.tap(find.text('Terminer'));
    await tester.pump();
    expect(find.text(t.finishHint), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    // Essai S4, m3 : l'aide flotte au-dessus des boutons, sans les couvrir.
    final hint = tester.getRect(find.text(t.finishHint));
    expect(hint.bottom, lessThanOrEqualTo(tester.getRect(find.text('Terminer')).top));
    expect(recorder.state, RecorderState.recording);
    await tester.longPress(find.text('Terminer'));
    await settle(tester);
    expect(find.text('Sortie terminée'), findsOneWidget);
    final name = proposedName(t, Sport.run, testPoint(0, 0).time);
    expect(find.widgetWithText(TextField, name), findsOneWidget);

    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    await tester.pump();
    expect(saved.single.name, name);
    expect(saved.single.points, hasLength(101));
    expect(savedNames, [name]);
    expect(recorder.journalFile.existsSync(), isFalse);
    expect(find.text('Départ'), findsOneWidget);
  });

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
    await settle(tester);
    expect(find.text('Sortie terminée'), findsOneWidget);
    expect(zero, findsNothing);
    expect(dash, findsWidgets);
  });

  testWidgets('GPS muet 20 s après Départ : message, Réessayer rouvre le flux', (tester) async {
    await show(tester);
    await tester.tap(find.text('Départ'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Recherche du GPS…'), findsOneWidget);
    final listens = location.recordingListens;
    await tester.pump(gpsSilenceLimit);
    expect(find.text('GPS indisponible'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(location.recordingListens, listens + 1);
    expect(find.text('Recherche du GPS…'), findsOneWidget);
    await send(tester, testPoint(0, 0));
    expect(find.text('GPS indisponible'), findsNothing);
    expect(find.text('Réessayer'), findsNothing);
  });

  testWidgets('Fin : Supprimer demande confirmation', (tester) async {
    await show(tester);
    await tester.tap(find.text('Départ'));
    await tester.pump();
    await tester.pump();
    await send(tester, testPoint(0, 0));
    await send(tester, testPoint(1, 3));
    await tester.longPress(find.text('Terminer'));
    await settle(tester);
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer cette sortie ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Sortie terminée'), findsOneWidget);
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Supprimer').last);
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(recorder.journalFile.existsSync(), isFalse);
    expect(find.text('Départ'), findsOneWidget);
  });

  testWidgets('sortie interrompue : reprendre ou enregistrer telle quelle', (tester) async {
    // Une première « vie » de l'application, arrêtée net.
    final crashed = newRecorder(location, dir);
    await crashed.start(Sport.hike);
    location.recordingController
      ..add(testPoint(0, 0))
      ..add(testPoint(1, 1000));
    await tester.pump();

    await show(tester);
    expect(find.text('Sortie interrompue'), findsOneWidget);
    expect(find.text('Reprendre la sortie interrompue'), findsOneWidget);
    await tester.tap(find.text("L'enregistrer telle quelle"));
    await tester.pump();
    expect(find.text('Sortie terminée'), findsOneWidget);
    expect(find.textContaining('1,00', findRichText: true), findsOneWidget);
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

  testWidgets('sortie interrompue : Reprendre rouvre le GPS', (tester) async {
    final crashed = newRecorder(location, dir);
    await crashed.start(Sport.run);
    location.recordingController.add(testPoint(0, 0));
    await tester.pump();

    await show(tester);
    await tester.tap(find.text('Reprendre la sortie interrompue'));
    await tester.pump();
    await tester.pump();
    expect(permissions.calls, ['location', 'notifications']);
    expect(recorder.state, RecorderState.recording);
    expect(find.text('Terminer'), findsOneWidget);
    await recorder.discard(); // coupe la veille du GPS muet (minuterie de 20 s)
  });
}

/// Quelques images, sans attendre la fin des minuteries périodiques (chrono).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

RecorderService newRecorder(FakeLocation location, Directory dir) => RecorderService(
  location: location,
  journalFile: File('${dir.path}/recording.journal'),
  autoPause: () async => true,
  tracker: fakeTracker,
);

/// Stockage des réglages qui échoue à la lecture.
class _BrokenStore extends MemoryKeyValueStore {
  @override
  Future<String?> read(String key) async => throw const FileSystemException('illisible');
}
