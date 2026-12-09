/// Services de l'application (données, enregistrement), créés au lancement et partagés par
/// les écrans via [SillageScope].
library;

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../data/activity_repository.dart';
import '../data/backup.dart';
import '../data/importer.dart';
import '../data/progress_data.dart';
import '../data/segment_repository.dart';
import '../data/settings_repository.dart';
import '../data/store.dart';
import '../record/location_source.dart';
import '../record/permissions.dart';
import '../record/recorder_service.dart';
import 'l10n/app_text.dart';
import 'settings/file_actions.dart';

/// Tout ce dont les écrans ont besoin.
class AppServices {
  /// Assemble des services (les tests passent leurs doublures).
  AppServices({
    required this.store,
    required this.settings,
    required this.activities,
    required this.segments,
    required this.recorder,
    required this.permissions,
    required this.location,
    ProgressData? progress,
    this.files = const DeviceFileActions(),
  }) : progress = progress ?? ProgressData(store),
       importer = ActivityImporter(activities),
       backup = BackupService(
         store,
         onRestored: () {
           activities.notifyChanged();
           segments.notifyChanged();
         },
       );

  /// Ouvre les données dans le dossier de l'application et crée l'enregistreur.
  static Future<AppServices> open(AppText t) async {
    final root = await getApplicationDocumentsDirectory();
    return create(
      await SillageStore.open(root),
      location: GeolocatorSource(
        notificationTitle: t.notificationTitle,
        notificationText: t.notificationText,
        channelName: t.notificationChannel,
      ),
      permissions: const DevicePermissions(),
    );
  }

  /// Services sur [store] avec les dépôts par défaut.
  static AppServices create(
    SillageStore store, {
    required LocationSource location,
    required PermissionGate permissions,
  }) {
    final settings = SettingsRepository(SqlKeyValueStore(store));
    return AppServices(
      store: store,
      settings: settings,
      activities: ActivityRepository(store, settings),
      segments: SegmentRepository(store),
      recorder: RecorderService(
        location: location,
        journalFile: store.journalFile,
        autoPause: settings.autoPause,
      ),
      permissions: permissions,
      location: location,
    );
  }

  /// Dossier des données, base et tracés.
  final SillageStore store;

  /// Réglages.
  final SettingsRepository settings;

  /// Activités.
  final ActivityRepository activities;

  /// Segments.
  final SegmentRepository segments;

  /// Import de fichiers et de l'archive Strava.
  final ActivityImporter importer;

  /// Records et carte de chaleur.
  final ProgressData progress;

  /// Choix de fichiers et partage (Import, Sauvegarde).
  final FileActions files;

  /// Sauvegarde et restauration.
  final BackupService backup;

  /// Enregistreur de sorties.
  final RecorderService recorder;

  /// Autorisations.
  final PermissionGate permissions;

  /// Positions GPS.
  final LocationSource location;
}

/// Donne les [AppServices] aux écrans : `SillageScope.of(context)`.
class SillageScope extends InheritedWidget {
  /// Rend [services] accessibles sous [child].
  const SillageScope({super.key, required this.services, required super.child});

  /// Services partagés.
  final AppServices services;

  /// Services du contexte.
  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SillageScope>()!.services;

  @override
  bool updateShouldNotify(SillageScope oldWidget) => services != oldWidget.services;
}
