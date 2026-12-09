/// Ce qui arrive sans geste de l'utilisateur : synchro Garmin à l'ouverture et au retour au
/// premier plan, avertissement d'expiration de la clé, fichiers partagés depuis une autre
/// application. Rien de bloquant : un échec ne fait au plus qu'un message.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/garmin/garmin_api.dart';
import 'l10n/app_text.dart';
import 'services.dart';
import 'settings/garmin_screen.dart';
import 'settings/garmin_text.dart';
import 'settings/import_screen.dart';
import 'share/share_inbox.dart';
import 'sport_text.dart';

/// Écoute l'ouverture de l'application et les fichiers reçus, autour de [child].
class AppEvents extends StatefulWidget {
  /// Crée l'écoute.
  const AppEvents({super.key, required this.child});

  /// Contenu (la coquille).
  final Widget child;

  @override
  State<AppEvents> createState() => _AppEventsState();
}

class _AppEventsState extends State<AppEvents> with WidgetsBindingObserver {
  AppServices? _services;
  StreamSubscription<List<SharedFile>>? _shared;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_services != null) return;
    final services = _services = SillageScope.of(context);
    WidgetsBinding.instance.addObserver(this);
    _shared = services.share.received.listen(_onShared);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_opened()));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_shared?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_opened());
  }

  void _push(Widget screen) =>
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)));

  void _openGarmin() => _push(const GarminScreen());

  void _onShared(List<SharedFile> files) {
    if (mounted) _push(ImportScreen(shared: files));
  }

  /// À l'ouverture : synchro Garmin si elle est due, puis avertissement d'expiration.
  Future<void> _opened() async {
    final garmin = _services!.garmin;
    final t = AppText.of(context);
    try {
      final result = await garmin.syncIfDue(defaultName: (a) => proposedName(t, a.sport, a.start));
      final text = garminResultText(t, result, asked: false);
      if (text != null && mounted) {
        final refused = result?.error == GarminError.keyRefused;
        showGarminMessage(context, text, onOpen: refused ? _openGarmin : null);
      }
      final expiry = await garmin.expiryToWarn();
      if (expiry != null && mounted) {
        final message = expiry.isBefore(DateTime.now())
            ? t.garminExpiredWarning
            : t.garminExpiryWarning(garminDay(expiry));
        showGarminMessage(context, message, onOpen: _openGarmin, replace: false);
      }
    } on Object {
      // Coffre illisible, base occupée… : l'application reste utilisable, l'état le dira.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
