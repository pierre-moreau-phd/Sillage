import 'dart:async';

import 'package:flutter/widgets.dart';

/// Horloge de l'interface (remplaçable dans les tests).
typedef Clock = DateTime Function();

/// Écran dont l'affichage dépend du jour (totaux de « Cette semaine ») : [onDayChanged] est
/// appelé au retour au premier plan et au passage de minuit, heure locale (relecture S4 5.11 :
/// rouverte un lundi, la liste montrait encore la semaine passée).
mixin DayWatch<T extends StatefulWidget> on State<T> {
  AppLifecycleListener? _lifecycle;
  Timer? _midnight;

  /// Heure courante.
  DateTime now();

  /// Le jour a peut-être changé : recalculer ce qui en dépend.
  void onDayChanged();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _changed);
    _arm();
  }

  void _changed() {
    if (!mounted) return;
    onDayChanged();
    _arm();
  }

  /// Minuteur jusqu'à minuit (une seconde après, pour tomber dans le nouveau jour).
  void _arm() {
    _midnight?.cancel();
    final t = now();
    final next = DateTime(t.year, t.month, t.day + 1);
    _midnight = Timer(next.difference(t) + const Duration(seconds: 1), _changed);
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}
