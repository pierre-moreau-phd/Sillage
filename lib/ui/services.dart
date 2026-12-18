/// Services de l'application (données, enregistrement), créés au lancement et partagés par
/// les écrans via [SillageScope].
library;

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../data/activity_repository.dart';
import '../data/backup.dart';
import '../data/circuits/brouter_api.dart';
import '../data/circuits/circuit_finder.dart';
import '../data/circuits/followed_circuit.dart';
import '../data/garmin/garmin_api.dart';
import '../data/garmin/garmin_status.dart';
import '../data/garmin/garmin_sync.dart';
import '../data/garmin/key_vault.dart';
import '../data/heat_data.dart';
import '../data/importer.dart';
import '../data/segment_repository.dart';
import '../data/settings_repository.dart';
import '../data/store.dart';
import '../data/track_shapes.dart';
import '../record/location_source.dart';
import '../record/permissions.dart';
import '../record/recorder_service.dart';
import 'l10n/app_text.dart';
import 'settings/file_actions.dart';
import 'share/share_inbox.dart';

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
    HeatData? heat,
    TrackShapes? shapes,
    this.files = const DeviceFileActions(),
    KeyVault? garminKey,
    GarminApi? garminApi,
    ShareInbox? share,
    CircuitFinder? circuits,
  }) : heat = heat ?? HeatData(store),
       shapes = shapes ?? TrackShapes(store),
       importer = ActivityImporter(activities),
       circuits = circuits ?? CircuitFinder(BrouterApi()),
       followed = FollowedCircuit(settings.kv, recorder),
       share = share ?? DeviceShareInbox() {
    backup = BackupService(
      store,
      onRestored: () {
        this.shapes.clear();
        activities.notifyChanged();
        segments.notifyChanged();
        // Sport proposé, pause automatique : ceux de la sauvegarde (essai S4, m9).
        settings.notifyChanged();
      },
    );
    garmin = GarminSync(
      api: garminApi ?? GarminApi(),
      vault: garminKey ?? MemoryKeyVault(),
      status: GarminStatusStore(settings.kv),
      importer: importer,
    );
  }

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
      garminKey: const SecureKeyVault(),
    );
  }

  /// Services sur [store] avec les dépôts par défaut.
  static AppServices create(
    SillageStore store, {
    required LocationSource location,
    required PermissionGate permissions,
    KeyVault? garminKey,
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
      garminKey: garminKey,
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

  /// Carte de chaleur.
  final HeatData heat;

  /// Formes des tracés (liste des activités, aperçus).
  final TrackShapes shapes;

  /// Choix de fichiers et partage (Import, Sauvegarde).
  final FileActions files;

  /// Sauvegarde et restauration.
  late final BackupService backup;

  /// Enregistreur de sorties.
  final RecorderService recorder;

  /// Recherche de circuits (seul le point de départ quitte le téléphone).
  final CircuitFinder circuits;

  /// Circuit choisi pour la sortie.
  final FollowedCircuit followed;

  /// Autorisations.
  final PermissionGate permissions;

  /// Positions GPS.
  final LocationSource location;

  /// Sorties de la montre Garmin (clé dans le coffre en vrai, en mémoire dans les tests).
  late final GarminSync garmin;

  /// Fichiers partagés depuis une autre application.
  final ShareInbox share;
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
