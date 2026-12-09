/// Autorisations de l'enregistrement : localisation précise, puis notifications (Android 13+).
library;

import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

/// État de l'accès à la position.
enum LocationAccess {
  /// Position précise autorisée, localisation activée.
  granted,

  /// Pas encore demandée, ou refusée une fois (on peut redemander).
  denied,

  /// Refusée définitivement : seuls les réglages de l'application peuvent la rendre.
  deniedForever,

  /// Autorisée mais approximative : inutilisable pour un tracé.
  approximate,

  /// Localisation coupée sur l'appareil.
  serviceDisabled,
}

/// Autorisations (remplaçables dans les tests).
abstract interface class PermissionGate {
  /// État actuel, sans rien demander.
  Future<LocationAccess> checkLocation();

  /// Demande la position (boîte de dialogue Android) si elle peut l'être, puis rend l'état.
  Future<LocationAccess> requestLocation();

  /// Demande les notifications (Android 13+ ; autorisées d'office avant). Vrai si accordées.
  Future<bool> requestNotifications();

  /// Ouvre les réglages de Sillage dans Android.
  Future<void> openAppSettings();

  /// Ouvre les réglages de localisation d'Android.
  Future<void> openLocationSettings();
}

/// [PermissionGate] de l'appareil (`geolocator` pour la position, `permission_handler` pour
/// les notifications).
class DevicePermissions implements PermissionGate {
  /// Crée l'accès aux autorisations.
  const DevicePermissions();

  @override
  Future<LocationAccess> checkLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceDisabled;
    return _access(await Geolocator.checkPermission());
  }

  @override
  Future<LocationAccess> requestLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceDisabled;
    var permission = await Geolocator.checkPermission();
    // Approximative seulement : redemander propose à l'utilisateur de passer en précise.
    if (permission == LocationPermission.denied || await _isApproximate(permission)) {
      permission = await Geolocator.requestPermission();
    }
    return _access(permission);
  }

  Future<bool> _isApproximate(LocationPermission p) async =>
      _granted(p) && await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced;

  Future<LocationAccess> _access(LocationPermission p) async {
    if (p == LocationPermission.deniedForever) return LocationAccess.deniedForever;
    if (!_granted(p)) return LocationAccess.denied;
    if (await _isApproximate(p)) return LocationAccess.approximate;
    return LocationAccess.granted;
  }

  bool _granted(LocationPermission p) =>
      p == LocationPermission.whileInUse || p == LocationPermission.always;

  @override
  Future<bool> requestNotifications() async {
    final status = await ph.Permission.notification.status;
    if (status.isGranted) return true;
    if (status.isPermanentlyDenied) return false;
    return (await ph.Permission.notification.request()).isGranted;
  }

  @override
  Future<void> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}
