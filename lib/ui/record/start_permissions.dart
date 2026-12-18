/// Autorisations demandées au moment du départ.
library;

import 'package:flutter/material.dart';

import '../../record/permissions.dart';
import '../l10n/app_text.dart';

/// Localisation précise, puis notifications (Android 13+) ; faux sans la localisation.
/// [onAccess] reçoit l'accès à la position dès qu'il est connu.
Future<bool> askStartPermissions(
  BuildContext context,
  PermissionGate permissions,
  ValueChanged<LocationAccess> onAccess,
) async {
  final t = AppText.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final access = await permissions.requestLocation();
  onAccess(access);
  if (access != LocationAccess.granted) return false;
  if (!await permissions.requestNotifications() && messenger.mounted) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(t.notificationsDenied),
          action: SnackBarAction(label: t.openAppSettings, onPressed: permissions.openAppSettings),
        ),
      );
  }
  return true;
}
