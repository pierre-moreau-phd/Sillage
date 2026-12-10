/// Types de l'enregistrement : état, fabrique de suivi, sortie interrompue.
library;

import '../domain/domain.dart';

/// État de l'enregistreur.
enum RecorderState {
  /// Rien en cours.
  idle,

  /// GPS écouté, points comptés.
  recording,

  /// Pause manuelle : GPS toujours écouté, points ignorés.
  paused,
}

/// Fabrique de `LiveTracker` (remplaçable dans les tests).
typedef TrackerFactory = LiveTracker Function(Sport sport, {bool autoPause});

/// Au plus, temps ajouté au chrono depuis la réception du dernier point : sans nouveau point
/// (GPS perdu), le chrono s'arrête au lieu d'inventer du temps de déplacement.
const maxChronoExtrapolation = Duration(seconds: 3);

/// Sans aucune position depuis l'ouverture du flux pendant ce temps, le GPS est dit muet. Le
/// flux de `geolocator` peut échouer côté Android sans erreur côté Dart (essai S2 : permission
/// `WAKE_LOCK` absente) ; l'écran propose alors de réessayer. Un premier point GPS à froid
/// arrive d'ordinaire en moins de 20 s dehors.
const gpsSilenceLimit = Duration(seconds: 20);

/// Activité finale tirée de [tracker] ; null s'il n'a gardé aucun point.
Activity? activityFromTracker(LiveTracker tracker, Sport sport, {String? id}) {
  final points = List.of(tracker.points);
  if (points.isEmpty) return null;
  final first = points.first.time, last = points.last.time;
  return Activity(
    id: id ?? newId(),
    sport: sport,
    name: '',
    start: first,
    points: points,
    // Une pause hors du tracé (avant le premier point, après le dernier) ne compte pas.
    pauses: [
      for (final p in tracker.pauses)
        if (p.end.isAfter(first) && p.start.isBefore(last)) p,
    ],
    source: ActivitySource.record,
  );
}

/// Identifiant de l'activité d'un enregistrement parti à [startedAt] (instant du Départ, lu
/// dans le journal) : 16 caractères hexadécimaux, les mêmes à chaque relecture du journal.
/// Ranger deux fois la même sortie (arrêt brutal entre la mise en base et l'effacement du
/// journal, puis « L'enregistrer telle quelle ») remplace donc la première au lieu de la
/// doubler (S5, relecture S4 1.6).
String recordingId(DateTime startedAt) =>
    startedAt.millisecondsSinceEpoch.toRadixString(16).padLeft(16, '0');

/// Sortie interrompue trouvée dans le journal au lancement.
class PendingRecording {
  /// Crée une description.
  const PendingRecording({
    required this.sport,
    required this.startedAt,
    required this.snapshot,
    required this.paused,
  });

  /// Sport.
  final Sport sport;

  /// Appui sur Départ, en UTC.
  final DateTime startedAt;

  /// État reconstruit à partir du journal.
  final LiveSnapshot snapshot;

  /// Vrai si la sortie était en pause manuelle.
  final bool paused;
}
