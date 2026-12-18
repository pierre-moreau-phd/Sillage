// Outils des tests de l'onglet Activités : vrais dépôts sur une base SQLite (FFI, sans isolat,
// pour que les requêtes aboutissent dans l'horloge simulée des tests de widgets) et vrai domaine.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:sillage/data/activity_repository.dart';
import 'package:sillage/data/prepare.dart';
import 'package:sillage/data/segment_repository.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/data/store.dart';
import 'package:sillage/data/track_shapes.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/recorder_service.dart';
import 'package:sillage/ui/l10n/app_text.dart';
import 'package:sillage/ui/services.dart';
import 'package:sillage/ui/tokens.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_domain.dart';
import '../support/fake_record.dart';

/// Services sur une base neuve dans [dir] ; calculs dans le fil courant. [settingsStore] et
/// [activities] remplacent le stockage des réglages et le dépôt (pannes simulées).
Future<AppServices> openActivityServices(
  Directory dir, {
  KeyValueStore? settingsStore,
  ActivityRepository Function(SillageStore store, SettingsRepository settings)? activities,
}) async {
  sqfliteFfiInit();
  final store = await SillageStore.open(dir, factory: databaseFactoryFfiNoIsolate);
  final settings = SettingsRepository(settingsStore ?? MemoryKeyValueStore());
  final location = FakeLocation();
  return AppServices(
    store: store,
    settings: settings,
    activities:
        activities?.call(store, settings) ?? ActivityRepository(store, settings, worker: runInline),
    segments: SegmentRepository(store, worker: runInline),
    shapes: TrackShapes(store, worker: runInline),
    recorder: RecorderService(
      location: location,
      journalFile: File('${dir.path}/recording.journal'),
      autoPause: () async => true,
      tracker: fakeTracker,
    ),
    permissions: FakePermissions(),
    location: location,
  );
}

/// Application minimale autour de [home], en français, thème clair.
Widget activityApp(AppServices services, Widget home) => SillageScope(
  services: services,
  child: MaterialApp(
    theme: sillageTheme(Brightness.light),
    locale: const Locale('fr'),
    supportedLocales: AppText.supportedLocales,
    localizationsDelegates: AppText.localizationsDelegates,
    home: home,
  ),
);

/// GPX de `test/fixtures/` lu par le vrai lecteur, renommé [name].
Activity fixtureActivity(String file, String name) =>
    parseGpx(File('test/fixtures/$file').readAsStringSync()).copyWith(name: name);
