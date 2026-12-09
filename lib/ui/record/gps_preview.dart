/// Aperçu du GPS avant le départ (recherche, précision).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/domain.dart';
import '../../record/location_source.dart';

/// Sans position pendant ce délai, l'aperçu repasse en « recherche » et rouvre le flux.
///
/// `geolocator` n'émet parfois rien (ni position ni erreur) si le flux est ouvert avant que son
/// service Android soit lié, juste après le lancement : rouvrir le flux règle ce cas.
const previewStaleAfter = Duration(seconds: 8);

/// Écoute les positions sans service de premier plan, tant que l'écran Avant est visible.
class GpsPreview extends ChangeNotifier {
  /// Aperçu des positions de [source].
  GpsPreview(this.source);

  /// Source des positions.
  final LocationSource source;

  StreamSubscription<TrackPoint>? _subscription;
  Timer? _watchdog;
  TrackPoint? _fix;
  bool _wanted = false;

  /// Dernière position reçue ; null pendant la recherche.
  TrackPoint? get fix => _fix;

  /// Vrai si le flux est ouvert.
  bool get running => _subscription != null;

  /// Ouvre le flux (sans effet s'il l'est déjà).
  void start() {
    _wanted = true;
    if (running) return;
    _listen();
  }

  void _listen() {
    _subscription = source.preview().listen(
      (p) {
        _fix = p;
        _arm();
        notifyListeners();
      },
      onError: (Object _) {
        _fix = null;
        notifyListeners();
      },
    );
    _arm();
  }

  void _arm() {
    _watchdog?.cancel();
    _watchdog = Timer(previewStaleAfter, () async {
      _fix = null;
      notifyListeners();
      final old = _subscription;
      _subscription = null;
      await old?.cancel();
      if (_wanted && _subscription == null) _listen();
    });
  }

  /// Ferme le flux ; à attendre avant d'ouvrir celui de l'enregistrement (`geolocator` n'en
  /// garde qu'un).
  Future<void> stop() async {
    _wanted = false;
    _watchdog?.cancel();
    _watchdog = null;
    final subscription = _subscription;
    _subscription = null;
    if (_fix != null) {
      _fix = null;
      notifyListeners();
    }
    await subscription?.cancel();
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
