/// Enregistrement d'une sortie : GPS, statistiques en direct, journal, activité finale.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../domain/domain.dart';
import 'journal.dart';
import 'location_source.dart';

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

/// Enregistre une sortie. Une seule à la fois ; vit aussi longtemps que l'application.
///
/// Chaque point reçu est d'abord écrit au journal, puis donné au `LiveTracker`. Le journal
/// n'est supprimé que par [discard] : après l'enregistrement en base, ou pour jeter la sortie.
class RecorderService extends ChangeNotifier {
  /// Crée l'enregistreur. [autoPause] lit le réglage au Départ ; [clock] et [tracker] sont
  /// remplaçables dans les tests.
  RecorderService({
    required this.location,
    required this.journalFile,
    required this.autoPause,
    TrackerFactory tracker = LiveTracker.new,
    DateTime Function() clock = DateTime.now,
  }) : _newTracker = tracker,
       _clock = clock;

  /// Source des positions.
  final LocationSource location;

  /// Fichier du journal (`recording.journal`).
  final File journalFile;

  /// Réglage de la pause automatique.
  final Future<bool> Function() autoPause;

  final TrackerFactory _newTracker;
  final DateTime Function() _clock;
  final _snapshots = StreamController<LiveSnapshot>.broadcast();

  RecorderState _state = RecorderState.idle;
  Sport? _sport;
  LiveTracker? _tracker;
  RecordingJournal? _journal;
  StreamSubscription<TrackPoint>? _subscription;
  DateTime? _lastReceipt;
  LiveSnapshot _snapshot = LiveSnapshot.empty;
  Object? _error;

  /// État actuel.
  RecorderState get state => _state;

  /// Sport de la sortie en cours (ou de la dernière terminée).
  Sport? get sport => _sport;

  /// Dernier état calculé.
  LiveSnapshot get snapshot => _snapshot;

  /// États successifs : un par point reçu, pause ou reprise.
  Stream<LiveSnapshot> get snapshots => _snapshots.stream;

  /// Points gardés (pour la carte).
  List<TrackPoint> get points => _tracker?.points ?? const [];

  /// Dernière erreur du GPS ou du calcul, effacée au point suivant ; null sinon.
  Object? get error => _error;

  /// Chrono affiché : temps de déplacement d'après les horodatages des points, plus le temps
  /// écoulé à l'horloge depuis la réception du dernier point (au plus
  /// [maxChronoExtrapolation], et rien en pause manuelle ou automatique).
  Duration chrono() {
    var ms = (_snapshot.moving * 1000).round();
    final receipt = _lastReceipt;
    if (_state == RecorderState.recording && !_snapshot.autoPaused && receipt != null) {
      final extra = _clock().difference(receipt).inMilliseconds;
      ms += extra.clamp(0, maxChronoExtrapolation.inMilliseconds);
    }
    return Duration(milliseconds: ms);
  }

  /// Sortie interrompue laissée par un arrêt brutal ; null s'il n'y en a pas ou si un
  /// enregistrement est en cours.
  PendingRecording? pending() {
    if (_state != RecorderState.idle) return null;
    final content = RecordingJournal.read(journalFile);
    if (content == null) return null;
    final tracker = _replay(content);
    return PendingRecording(
      sport: content.header.sport,
      startedAt: content.header.startedAt,
      snapshot: tracker.snapshot,
      paused: content.endsPaused,
    );
  }

  /// Départ : journal neuf, flux GPS du service de premier plan.
  Future<void> start(Sport sport) async {
    if (_state != RecorderState.idle) throw StateError('Un enregistrement est déjà en cours.');
    final auto = await autoPause();
    final header = JournalHeader(sport: sport, autoPause: auto, startedAt: _now());
    _journal = RecordingJournal.create(journalFile, header);
    _begin(sport, _newTracker(sport, autoPause: auto), RecorderState.recording);
  }

  /// « Reprendre la sortie interrompue » : rejoue le journal et rouvre le GPS. L'interruption
  /// (du dernier événement du journal à maintenant) compte comme une pause manuelle : ni
  /// distance ni temps de déplacement inventés pendant que l'application était arrêtée.
  void resumePending() {
    if (_state != RecorderState.idle) throw StateError('Un enregistrement est déjà en cours.');
    final content = RecordingJournal.read(journalFile);
    if (content == null) throw StateError('Aucune sortie interrompue.');
    final tracker = _replay(content);
    final journal = _journal = RecordingJournal.append(journalFile);
    final last = content.lastTime;
    final paused = content.endsPaused;
    if (!paused && last != null) {
      final now = _now();
      final to = now.isAfter(last) ? now : last;
      tracker.pause(last);
      journal.pause(last);
      tracker.resume(to);
      journal.resume(to);
    }
    _begin(content.header.sport, tracker, paused ? RecorderState.paused : RecorderState.recording);
  }

  /// « L'enregistrer telle quelle » : l'activité du journal, sans rouvrir le GPS ; null sans
  /// point gardé. Le journal reste jusqu'à [discard].
  Activity? finishPending() {
    final content = RecordingJournal.read(journalFile);
    if (content == null) return null;
    final tracker = _replay(content);
    if (content.endsPaused) tracker.resume(content.lastTime!);
    _sport = content.header.sport;
    _snapshot = tracker.snapshot;
    return _build(tracker, content.header.sport);
  }

  /// Pause manuelle.
  void pause() {
    if (_state != RecorderState.recording) return;
    final at = _now();
    _tracker!.pause(at);
    _journal!.pause(at);
    _state = RecorderState.paused;
    _lastReceipt = null;
    _refresh();
  }

  /// Reprise après une pause manuelle.
  void resume() {
    if (_state != RecorderState.paused) return;
    final at = _now();
    _tracker!.resume(at);
    _journal!.resume(at);
    _state = RecorderState.recording;
    _lastReceipt = null;
    _refresh();
  }

  /// Termine : coupe le GPS et rend l'activité (points nettoyés, pauses) ; null sans point
  /// gardé. Le journal reste jusqu'à [discard] : un arrêt brutal sur l'écran de fin ne perd
  /// pas la sortie.
  Future<Activity?> finish() async {
    if (_state == RecorderState.idle) throw StateError('Aucun enregistrement en cours.');
    final tracker = _tracker!;
    if (_state == RecorderState.paused) {
      final at = _now();
      tracker.resume(at);
      _journal!.resume(at);
    }
    await _stop();
    _snapshot = tracker.snapshot;
    notifyListeners();
    return _build(tracker, _sport!);
  }

  /// Abandonne la sortie (en cours ou terminée) : GPS coupé, journal supprimé.
  Future<void> discard() async {
    await _stop();
    if (journalFile.existsSync()) journalFile.deleteSync();
    _tracker = null;
    _snapshot = LiveSnapshot.empty;
    _error = null;
    notifyListeners();
  }

  void _begin(Sport sport, LiveTracker tracker, RecorderState state) {
    _sport = sport;
    _tracker = tracker;
    _state = state;
    _lastReceipt = null;
    _error = null;
    _subscription = location.recording().listen(
      _onPoint,
      onError: (Object e) {
        _error = e;
        notifyListeners();
      },
    );
    _refresh();
  }

  void _onPoint(TrackPoint p) {
    if (_state != RecorderState.recording) return;
    // Le journal d'abord : un point écrit survit à une erreur de calcul ou à un arrêt brutal.
    _journal!.point(p);
    try {
      _tracker!.add(p);
      _lastReceipt = _clock();
      _error = null;
    } on Object catch (e) {
      _error = e;
    }
    _refresh();
  }

  void _refresh() {
    try {
      _snapshot = _tracker!.snapshot;
    } on Object catch (e) {
      _error = e;
    }
    _snapshots.add(_snapshot);
    notifyListeners();
  }

  Future<void> _stop() async {
    await _subscription?.cancel();
    _subscription = null;
    _journal?.close();
    _journal = null;
    _state = RecorderState.idle;
    _lastReceipt = null;
  }

  LiveTracker _replay(JournalContent content) {
    final tracker = _newTracker(content.header.sport, autoPause: content.header.autoPause);
    content.replay(tracker);
    return tracker;
  }

  /// Instant présent en UTC, à la milliseconde (comme le journal : la relecture redonne les
  /// mêmes appels).
  DateTime _now() =>
      DateTime.fromMillisecondsSinceEpoch(_clock().millisecondsSinceEpoch, isUtc: true);

  static Activity? _build(LiveTracker tracker, Sport sport) {
    final points = List.of(tracker.points);
    if (points.isEmpty) return null;
    final first = points.first.time, last = points.last.time;
    return Activity(
      id: newId(),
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

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _journal?.close();
    unawaited(_snapshots.close());
    super.dispose();
  }
}
