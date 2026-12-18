/// Textes de la synchronisation Garmin : raisons d'échec, ligne d'état, messages après une
/// synchro (partagés par les Réglages, l'écran Garmin, la coquille et la liste des activités).
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/garmin/garmin_api.dart';
import '../../data/garmin/garmin_status.dart';
import '../l10n/app_text.dart';

/// Jour et heure, à l'heure locale : « 9 déc., 14:02 ».
String garminWhen(DateTime at) {
  final local = at.toLocal();
  return '${DateFormat.MMMd('fr').format(local)}, ${DateFormat.Hm('fr').format(local)}';
}

/// Jour, à l'heure locale : « 12 mars 2027 ».
String garminDay(DateTime at) => DateFormat.yMMMd('fr').format(at.toLocal());

/// Raison d'un échec, en français (jamais le détail du serveur).
String garminErrorText(AppText t, GarminError error) => switch (error) {
  GarminError.keyRefused || GarminError.tokenRefused => t.garminErrorKeyRefused,
  GarminError.network => t.garminErrorNetwork,
  GarminError.rateLimited => t.garminErrorRateLimited,
  GarminError.notFound || GarminError.server => t.garminErrorServer,
  GarminError.local => t.garminErrorLocal,
};

/// Ligne d'état : en cours, attente imposée par Garmin, dernier échec, dernière synchro.
String garminStatusLine(AppText t, GarminStatus s, {required bool running, DateTime? now}) {
  final error = s.error, retryAt = s.retryAt, lastSync = s.lastSync, errorAt = s.errorAt;
  if (running) return t.garminStatusRunning;
  if (retryAt != null && retryAt.isAfter(now ?? DateTime.now())) {
    return t.garminStatusWaiting(DateFormat.Hm('fr').format(retryAt.toLocal()));
  }
  if (error != null && errorAt != null) {
    return t.garminStatusError(garminWhen(errorAt), garminErrorText(t, error));
  }
  if (lastSync == null) return t.garminStatusNever;
  return t.garminStatusSynced(garminWhen(lastSync), t.garminStatusAdded(s.added));
}

/// Message après une synchro, ou null s'il n'y a rien à dire ([asked] : demandée par un geste,
/// on dit aussi « rien de neuf », « aucune clé » et les échecs).
String? garminResultText(AppText t, GarminSyncResult? r, {required bool asked}) {
  if (r == null) return null;
  final error = r.error;
  if (r.added > 0) return t.garminAdded(r.added);
  if (r.completed > 0) return t.garminCompleted(r.completed);
  return switch (r.outcome) {
    GarminSyncOutcome.noKey => asked ? t.garminNoKey : null,
    GarminSyncOutcome.busy => asked ? t.garminBusy : null,
    GarminSyncOutcome.done => asked ? t.garminNothingNew : null,
    GarminSyncOutcome.waiting || GarminSyncOutcome.failed =>
      error != null && (asked || error == GarminError.keyRefused)
          ? t.garminSyncFailed(garminErrorText(t, error))
          : null,
  };
}

/// Montre [text] dans un message discret en bas de l'écran ; [onOpen] : action « Voir » ;
/// [replace] faux : le message attend la fin du précédent.
void showGarminMessage(
  BuildContext context,
  String text, {
  VoidCallback? onOpen,
  bool replace = true,
}) {
  final t = AppText.of(context);
  final messenger = ScaffoldMessenger.of(context);
  if (replace) messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(text),
      action: onOpen == null ? null : SnackBarAction(label: t.garminOpen, onPressed: onOpen),
    ),
  );
}
