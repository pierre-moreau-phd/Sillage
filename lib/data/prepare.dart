/// Préparation d'une activité avant écriture : tracé encodé, statistiques, passages.
///
/// Fonctions pures, lancées hors du fil de l'interface (`Isolate.run`) : un gros import ou une
/// longue sortie ne gèle pas l'écran.
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import '../domain/domain.dart';
import 'track_codec.dart';

/// Signature de `computeStats` (remplaçable dans les tests).
typedef StatsFunction = ActivityStats Function(Activity a, {bool autoPause});

/// Signature de `findEfforts` (remplaçable dans les tests).
typedef EffortsFunction = List<SegmentEffort> Function(Segment s, Activity a);

/// Exécute un calcul, en principe dans un autre isolat ([runInIsolate]).
///
/// Le calcul passé ne doit capturer que des données transmissibles (pas de base, pas de flux) :
/// on le construit dans une fonction de premier niveau.
typedef Worker = Future<T> Function<T>(FutureOr<T> Function() task);

/// [Worker] par défaut : `Isolate.run`.
Future<T> runInIsolate<T>(FutureOr<T> Function() task) => Isolate.run(task);

/// [Worker] sans isolat (tests de widgets, petites tâches).
Future<T> runInline<T>(FutureOr<T> Function() task) async => task();

/// Activité prête à écrire.
class PreparedActivity {
  /// Crée une préparation.
  const PreparedActivity(
    this.activity,
    this.stats,
    this.track,
    this.efforts, {
    required this.autoPause,
  });

  /// Activité telle qu'elle sera relue (points quantifiés comme dans le fichier `.trk`).
  final Activity activity;

  /// Statistiques calculées sur [activity].
  final ActivityStats stats;

  /// Tracé encodé (`track_codec.dart`).
  final Uint8List track;

  /// Passages de [activity] sur les segments existants.
  final List<SegmentEffort> efforts;

  /// Pause automatique des statistiques, rangée avec l'activité.
  final bool autoPause;

  /// Même préparation sous un autre nom (le nom ne change ni statistiques ni passages).
  PreparedActivity renamed(String name) =>
      PreparedActivity(activity.copyWith(name: name), stats, track, efforts, autoPause: autoPause);
}

/// Prépare [a] : encode le tracé, le relit (les statistiques portent donc sur les points tels
/// qu'ils seront relus), calcule les statistiques et cherche les passages sur [segments] du
/// même sport.
PreparedActivity prepareActivity(
  Activity a, {
  required bool autoPause,
  required List<Segment> segments,
  StatsFunction stats = computeStats,
  EffortsFunction efforts = findEfforts,
}) {
  final track = encodeTrack(a.points);
  final points = decodeTrack(track);
  final stored = Activity(
    id: a.id,
    sport: a.sport,
    name: a.name,
    start: points.first.time,
    points: points,
    pauses: a.pauses,
    source: a.source,
    watch: a.watch,
  );
  return PreparedActivity(stored, stats(stored, autoPause: autoPause), track, [
    for (final s in segments)
      if (s.sport == a.sport) ...efforts(s, stored),
  ], autoPause: autoPause);
}
