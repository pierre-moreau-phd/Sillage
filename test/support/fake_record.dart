// Doublures de la couche enregistrement : positions et autorisations.

import 'dart:async';

import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/location_source.dart';
import 'package:sillage/record/permissions.dart';

/// Positions poussées à la main ; compte les écoutes de chaque flux.
class FakeLocation implements LocationSource {
  /// Flux d'aperçu.
  final previewController = StreamController<TrackPoint>.broadcast();

  /// Flux d'enregistrement.
  final recordingController = StreamController<TrackPoint>.broadcast();

  /// Nombre d'écoutes du flux d'enregistrement.
  int recordingListens = 0;

  /// Nombre d'écoutes du flux d'aperçu.
  int previewListens = 0;

  @override
  Stream<TrackPoint> preview() {
    previewListens++;
    return previewController.stream;
  }

  @override
  Stream<TrackPoint> recording() {
    recordingListens++;
    return recordingController.stream;
  }

  /// Vrai si quelqu'un écoute le flux d'enregistrement.
  bool get recordingActive => recordingController.hasListener;

  /// Vrai si quelqu'un écoute l'aperçu.
  bool get previewActive => previewController.hasListener;

  /// Ferme les flux.
  Future<void> close() async {
    await previewController.close();
    await recordingController.close();
  }
}

/// Autorisations scriptées ; garde l'ordre des demandes.
class FakePermissions implements PermissionGate {
  /// Crée des autorisations : [current] avant demande, [afterRequest] après.
  FakePermissions({
    this.current = LocationAccess.denied,
    this.afterRequest = LocationAccess.granted,
    this.notifications = true,
  });

  /// État avant demande.
  LocationAccess current;

  /// État rendu par une demande.
  LocationAccess afterRequest;

  /// Réponse à la demande de notifications.
  bool notifications;

  /// Demandes faites, dans l'ordre (`location`, `notifications`, `appSettings`…).
  final calls = <String>[];

  @override
  Future<LocationAccess> checkLocation() async => current;

  @override
  Future<LocationAccess> requestLocation() async {
    calls.add('location');
    return current = afterRequest;
  }

  @override
  Future<bool> requestNotifications() async {
    calls.add('notifications');
    return notifications;
  }

  @override
  Future<void> openAppSettings() async => calls.add('appSettings');

  @override
  Future<void> openLocationSettings() async => calls.add('locationSettings');
}

/// Point d'essai à [seconds] du départ, [meters] vers l'est.
TrackPoint testPoint(int seconds, double meters, {double accuracy = 4}) => TrackPoint(
  time: DateTime.utc(2026, 12, 1, 9).add(Duration(seconds: seconds)),
  lat: 48.83,
  lon: 2.42 + meters / 73000,
  ele: 45,
  accuracy: accuracy,
);
