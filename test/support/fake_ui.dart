// Outils des tests d'écrans (lot S3b) : services sur une vraie base (SQLite par FFI, sans
// isolat), choix de fichiers et partage scriptés, application minimale autour d'un écran.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/circuits/circuit_finder.dart';
import 'package:sillage/data/garmin/garmin_api.dart';
import 'package:sillage/data/garmin/key_vault.dart';
import 'package:sillage/data/heat_data.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/segment_repository.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/data/track_shapes.dart';
import 'package:sillage/record/recorder_service.dart';
import 'package:sillage/ui/l10n/app_text.dart';
import 'package:sillage/ui/services.dart';
import 'package:sillage/ui/settings/file_actions.dart';
import 'package:sillage/ui/share/share_inbox.dart';
import 'package:sillage/ui/tokens.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_record.dart';

/// Choix de fichiers scriptés : [picks] et [pick] sont rendus puis vidés ; les fichiers
/// partagés sont gardés dans [shared].
class FakeFileActions implements FileActions {
  /// Crée la doublure ; [temp] sert de dossier temporaire.
  FakeFileActions(this.temp);

  /// Dossier temporaire.
  final Directory temp;

  /// Prochain choix de plusieurs fichiers.
  List<File> picks = [];

  /// Prochain choix d'un fichier (null : l'utilisateur annule).
  File? pick;

  /// Fichiers partagés.
  final List<File> shared = [];

  /// Nombre de nettoyages demandés.
  int cleanUps = 0;

  /// Copies enregistrées par [saveAs] (contenu au moment de l'appel).
  final List<List<int>> saved = [];

  /// Faux : l'utilisateur annule le prochain « Enregistrer sous ».
  bool saveAccepted = true;

  /// Vrai : le partage ne finit jamais (partage vers Sillage lui-même).
  bool shareHangs = false;

  /// Sélecteurs ouverts.
  int pickerOpens = 0;

  /// Non null : le sélecteur reste ouvert jusqu'à ce que ce futur finisse.
  Future<void>? pickerOpen;

  @override
  Future<List<File>> pickFiles() async {
    pickerOpens++;
    await pickerOpen;
    final files = picks;
    picks = [];
    return files;
  }

  @override
  Future<File?> pickFile() async {
    pickerOpens++;
    await pickerOpen;
    final file = pick;
    pick = null;
    return file;
  }

  @override
  Future<void> share(File file) {
    shared.add(file);
    return shareHangs ? Completer<void>().future : Future.value();
  }

  /// Circuits ouverts dans Garmin Connect.
  final List<File> toGarmin = [];

  /// Faux : Garmin Connect n'est pas sur le téléphone.
  bool garminConnect = true;

  @override
  Future<bool> openInGarminConnect(File file) async {
    if (garminConnect) toGarmin.add(file);
    return garminConnect;
  }

  @override
  Future<bool> saveAs(File file, {required String mimeType}) async {
    if (!saveAccepted) return false;
    saved.add(file.readAsBytesSync());
    return true;
  }

  @override
  Future<Directory> tempDir() async => temp;

  @override
  Future<void> cleanUp() async => cleanUps++;
}

/// Fichiers partagés scriptés : [send] fait arriver un lot.
class FakeShareInbox implements ShareInbox {
  final _controller = StreamController<List<SharedFile>>.broadcast();

  @override
  Stream<List<SharedFile>> get received => _controller.stream;

  /// Fait arriver [files] comme un partage Android.
  void send(List<SharedFile> files) => _controller.add(files);
}

/// Base de test et ses services : vrai domaine, calculs sans isolat (sauf import et sauvegarde,
/// qui gardent le leur : les attendre avec [pumpUntil]).
class UiHarness {
  UiHarness._(this.dir, this.store, this.files, this.services, this.share);

  /// Ouvre une base neuve dans un dossier temporaire ; [garminKey] et [garminApi] : coffre et
  /// client Garmin (sans clé par défaut : aucun appel).
  static Future<UiHarness> open({
    KeyVault? garminKey,
    GarminApi? garminApi,
    CircuitFinder? circuits,
  }) async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('sillage_ui_');
    final store = await SillageStore.open(
      Directory('${dir.path}/data'),
      factory: databaseFactoryFfiNoIsolate,
    );
    final files = FakeFileActions(await Directory('${dir.path}/tmp').create());
    final settings = SettingsRepository(SqlKeyValueStore(store));
    final location = FakeLocation();
    final share = FakeShareInbox();
    final services = AppServices(
      store: store,
      settings: settings,
      activities: ActivityRepository(store, settings, worker: runInline),
      segments: SegmentRepository(store, worker: runInline),
      recorder: RecorderService(
        location: location,
        journalFile: store.journalFile,
        autoPause: settings.autoPause,
      ),
      permissions: FakePermissions(),
      location: location,
      heat: HeatData(store, worker: runInline),
      shapes: TrackShapes(store, worker: runInline),
      files: files,
      garminKey: garminKey,
      garminApi: garminApi,
      share: share,
      circuits: circuits,
    );
    return UiHarness._(dir, store, files, services, share);
  }

  /// Dossier de travail.
  final Directory dir;

  /// Base.
  final SillageStore store;

  /// Fichiers scriptés.
  final FakeFileActions files;

  /// Services donnés aux écrans.
  final AppServices services;

  /// Partages scriptés.
  final FakeShareInbox share;

  /// Ferme la base et supprime le dossier.
  Future<void> close() async {
    await store.close();
    await dir.delete(recursive: true);
  }

  /// Application minimale (thème, français) autour de [home].
  Widget app(Widget home) => SillageScope(
    services: services,
    child: MaterialApp(
      theme: sillageTheme(Brightness.light),
      locale: const Locale('fr'),
      supportedLocales: AppText.supportedLocales,
      localizationsDelegates: AppText.localizationsDelegates,
      home: home,
    ),
  );
}

/// Laisse les entrées-sorties réelles avancer (base, isolats), puis redessine.
Future<void> settle(WidgetTester tester, [int ms = 30]) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
  await tester.pumpAndSettle();
}

/// Laisse avancer le temps réel puis redessine, jusqu'à trouver [finder] (au plus [tries] fois).
///
/// Sans `pumpAndSettle` : une barre de progression sans fin ne se « pose » jamais.
Future<void> pumpUntil(WidgetTester tester, Finder finder, {int tries = 200}) async {
  for (var i = 0; i < tries; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}
