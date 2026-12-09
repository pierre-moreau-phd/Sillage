/// Positions GPS : flux d'aperçu (avant Départ) et flux d'enregistrement (service de premier
/// plan Android).
library;

import 'package:geolocator/geolocator.dart';

import '../domain/domain.dart';

/// Intervalle demandé entre deux positions.
const gpsInterval = Duration(seconds: 1);

/// Source de positions (remplaçable dans les tests).
abstract interface class LocationSource {
  /// Positions tant qu'on écoute, sans service de premier plan : état du GPS avant Départ.
  Stream<TrackPoint> preview();

  /// Positions de l'enregistrement, dans le service de premier plan (notification visible,
  /// écran éteint compris). À n'écouter qu'après une action de l'utilisateur (Départ, Reprendre).
  Stream<TrackPoint> recording();
}

/// [LocationSource] de l'appareil, par `geolocator`.
///
/// GPS brut d'Android (`forceLocationManager`) : pas de fusion Wi-Fi ou réseau, c'est ce qu'il
/// faut pour un tracé sportif (et le seul fournisseur qui répond sur l'émulateur, voir
/// `docs/architecture.md`). Précision maximale, une position par seconde, sans filtre de
/// distance. `geolocator` ne garde qu'un flux à la fois : annuler l'aperçu avant d'écouter
/// l'enregistrement.
class GeolocatorSource implements LocationSource {
  /// Crée la source ; les textes de la notification viennent des ARB.
  const GeolocatorSource({
    required this.notificationTitle,
    required this.notificationText,
    required this.channelName,
  });

  /// Titre de la notification (« Sillage enregistre »).
  final String notificationTitle;

  /// Texte de la notification.
  final String notificationText;

  /// Nom du canal de notification (visible dans les réglages Android).
  final String channelName;

  @override
  Stream<TrackPoint> preview() =>
      Geolocator.getPositionStream(locationSettings: _settings(null)).map(pointFromPosition);

  @override
  Stream<TrackPoint> recording() => Geolocator.getPositionStream(
    locationSettings: _settings(
      ForegroundNotificationConfig(
        notificationTitle: notificationTitle,
        notificationText: notificationText,
        notificationChannelName: channelName,
        // Petite icône propre (res/drawable/ic_notification.xml), pas l'icône de l'application.
        notificationIcon: const AndroidResource(name: 'ic_notification', defType: 'drawable'),
        // Processeur tenu éveillé écran éteint ; notification non balayable.
        enableWakeLock: true,
        setOngoing: true,
      ),
    ),
  ).map(pointFromPosition);

  AndroidSettings _settings(ForegroundNotificationConfig? notification) => AndroidSettings(
    accuracy: LocationAccuracy.best,
    distanceFilter: 0,
    forceLocationManager: true,
    intervalDuration: gpsInterval,
    foregroundNotificationConfig: notification,
  );
}

/// Point Sillage d'une position `geolocator`.
///
/// `geolocator` rend une altitude de 0 quand Android n'en a pas (sans précision verticale) :
/// ce cas devient « altitude inconnue ».
TrackPoint pointFromPosition(Position p) => TrackPoint(
  time: p.timestamp.toUtc(),
  lat: p.latitude,
  lon: p.longitude,
  ele: p.altitude == 0 && p.altitudeAccuracy == 0 ? null : p.altitude,
  accuracy: p.accuracy,
);
