/// Verrou commun des écritures de fond (S5, relecture S4 1.1) : restauration, sauvegarde,
/// import, synchro Garmin et écritures d'activités ne se croisent jamais.
library;

import 'dart:async';

/// Verrou d'exclusion mutuelle, réentrant : une tâche lancée depuis une autre tâche du verrou
/// (l'import d'une sortie Garmin pendant la synchro, l'écriture d'une activité pendant un import)
/// s'exécute aussitôt, sans attendre.
///
/// - [run] attend son tour (premier arrivé, premier servi) : la restauration attend la fin de
///   la synchro en cours ;
/// - [tryRun] ne démarre que si le verrou est libre : une synchro ne démarre pas pendant une
///   restauration ou un import.
class DataLock {
  final _owner = Object();
  // Fin de la dernière tâche lancée ; null si aucune ne tient le verrou ni ne l'attend (on ne
  // garde pas de futur d'une autre zone : un test à temps simulé l'attendrait sans fin).
  Future<void>? _tail;
  int _held = 0;

  /// Vrai si une tâche tient le verrou ou l'attend.
  bool get busy => _held > 0;

  bool get _inside => Zone.current[_owner] == true;

  /// Exécute [task] seul, après les tâches déjà en cours ou en attente.
  Future<T> run<T>(Future<T> Function() task) {
    if (_inside) return task();
    _held++;
    final previous = _tail;
    final done = Completer<void>();
    final mine = _tail = done.future;
    Future<T> body() async {
      try {
        if (previous != null) await previous;
        return await runZoned(task, zoneValues: {_owner: true});
      } finally {
        _held--;
        if (identical(_tail, mine)) _tail = null;
        done.complete();
      }
    }

    return body();
  }

  /// Exécute [task] seul si le verrou est libre ; sinon rend null sans rien faire.
  Future<T?> tryRun<T>(Future<T> Function() task) {
    if (_inside) return task();
    if (busy) return Future<T?>.value();
    return run(task);
  }
}
