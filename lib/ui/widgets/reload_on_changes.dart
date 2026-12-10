import 'dart:async';

import 'package:flutter/widgets.dart';

import '../services.dart';

/// Écran qui se recharge à chaque changement des données : charge une fois à l'ouverture, puis
/// à chaque événement des flux de [changesOf] (ajout, import, restauration…).
mixin ReloadOnChanges<T extends StatefulWidget> on State<T> {
  final List<StreamSubscription<void>> _subscriptions = [];
  bool _started = false;

  /// Flux à écouter, pris dans les services.
  List<Stream<void>> changesOf(AppServices services);

  /// Relit les données (appelle `setState` si l'écran est encore monté).
  Future<void> reload();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    for (final stream in changesOf(SillageScope.of(context))) {
      _subscriptions.add(stream.listen((_) => unawaited(_reload())));
    }
    unawaited(_reload());
  }

  /// Une erreur de relecture est signalée au lieu de se perdre dans un futur non attendu.
  Future<void> _reload() async {
    try {
      await reload();
    } on Object catch (e, s) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s));
    }
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    super.dispose();
  }
}
