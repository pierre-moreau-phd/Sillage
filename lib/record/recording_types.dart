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
