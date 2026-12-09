import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/journal.dart';
import 'package:sillage/record/recorder_service.dart';

import '../support/fake_domain.dart';
import '../support/fake_record.dart';

void main() {
  late Directory dir;
  late File journal;
  late FakeLocation location;
  late DateTime now;

  RecorderService recorder({bool autoPause = true, TrackerFactory tracker = fakeTracker}) =>
      RecorderService(
        location: location,
        journalFile: journal,
        autoPause: () async => autoPause,
        tracker: tracker,
        clock: () => now,
      );

  /// Pousse un point et attend sa livraison.
  Future<void> send(TrackPoint p) async {
    now = p.time.add(const Duration(milliseconds: 200));
    location.recordingController.add(p);
    await pumpEventQueue();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_recorder_');
    journal = File('${dir.path}/recording.journal');
    location = FakeLocation();
    now = DateTime.utc(2026, 12, 1, 8, 59, 55);
  });
  tearDown(() => dir.delete(recursive: true));

  test('départ, points, pause, reprise, fin : activité complète, journal gardé', () async {
    final r = recorder(autoPause: false);
    expect(r.state, RecorderState.idle);
    await r.start(Sport.ride);
    expect(r.state, RecorderState.recording);
    expect(location.recordingActive, isTrue);
    expect(RecordingJournal.read(journal)!.header.autoPause, isFalse);

    await send(testPoint(0, 0));
    await send(testPoint(1, 5));
    r.pause();
    expect(r.state, RecorderState.paused);
    await send(testPoint(2, 10)); // ignoré
    now = testPoint(20, 0).time;
    r.resume();
    await send(testPoint(21, 15));
    expect(r.snapshot.pointCount, 3);

    final a = (await r.finish())!;
    expect(r.state, RecorderState.idle);
    expect(location.recordingActive, isFalse);
    expect(a.sport, Sport.ride);
    expect(a.source, ActivitySource.record);
    expect(a.name, isEmpty);
    expect(a.id, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(a.start, testPoint(0, 0).time);
    expect(a.points, hasLength(3));
    expect(a.pauses, hasLength(1));
    expect(a.pauses.single.end, testPoint(20, 0).time);
    // Le journal reste jusqu'à discard (arrêt brutal sur l'écran de fin).
    expect(journal.existsSync(), isTrue);
    await r.discard();
    expect(journal.existsSync(), isFalse);
    expect(r.snapshot, LiveSnapshot.empty);
  });

  test('finir en pause : la pause est close, sans dépasser le tracé', () async {
    final r = recorder();
    await r.start(Sport.run);
    await send(testPoint(0, 0));
    await send(testPoint(1, 3));
    r.pause();
    now = testPoint(60, 0).time;
    final a = (await r.finish())!;
    expect(a.pauses, isEmpty); // pause après le dernier point : sans effet
    expect(RecordingJournal.read(journal)!.endsPaused, isFalse);
  });

  test('aucun point : finish rend null', () async {
    final r = recorder();
    await r.start(Sport.walk);
    expect(await r.finish(), isNull);
  });

  test('chrono : déplacement d’après les points + horloge depuis le dernier point', () async {
    final r = recorder();
    await r.start(Sport.run);
    expect(r.chrono(), Duration.zero);
    await send(testPoint(0, 0));
    await send(testPoint(10, 30));
    expect(r.chrono(), const Duration(seconds: 10));
    // 10 s entre les points, dernier reçu il y a 200 ms.
    now = now.add(const Duration(milliseconds: 200));
    expect(r.chrono(), const Duration(seconds: 10, milliseconds: 200));
    now = now.add(const Duration(seconds: 1));
    expect(r.chrono(), const Duration(seconds: 11, milliseconds: 200));
    // Plus de point : le chrono s'arrête après maxChronoExtrapolation.
    now = now.add(const Duration(minutes: 5));
    expect(r.chrono(), const Duration(seconds: 10) + maxChronoExtrapolation);
    r.pause();
    expect(r.chrono(), const Duration(seconds: 10));
  });

  test('arrêt brutal puis « Reprendre » : l’interruption compte comme une pause', () async {
    final first = recorder();
    await first.start(Sport.run);
    await send(testPoint(0, 0));
    await send(testPoint(1, 3));
    await send(testPoint(2, 6));
    // Arrêt brutal : ni finish ni discard ; une autre instance relit le journal.
    final second = recorder();
    final pending = second.pending()!;
    expect(pending.sport, Sport.run);
    expect(pending.paused, isFalse);
    expect(pending.snapshot.pointCount, 3);
    expect(pending.snapshot.distance, closeTo(6, 0.1));

    now = testPoint(300, 0).time;
    second.resumePending();
    expect(second.state, RecorderState.recording);
    expect(second.pending(), isNull);
    await send(testPoint(301, 500));
    await send(testPoint(302, 503));
    final a = (await second.finish())!;
    expect(a.points, hasLength(5));
    expect(a.pauses.single, TimeRange(testPoint(2, 0).time, testPoint(300, 0).time));
    // Distance : ni le saut de 494 m pendant l'arrêt, ni le temps.
    expect(second.snapshot.distance, closeTo(9, 0.1));
  });

  test('« L’enregistrer telle quelle » : activité du journal sans GPS', () async {
    final first = recorder();
    await first.start(Sport.hike);
    await send(testPoint(0, 0));
    await send(testPoint(1, 2));
    first.pause();

    final second = recorder();
    expect(second.pending()!.paused, isTrue);
    final listens = location.recordingListens;
    final a = second.finishPending()!;
    expect(location.recordingListens, listens);
    expect(a.sport, Sport.hike);
    expect(a.points, hasLength(2));
    expect(second.sport, Sport.hike);
    expect(second.snapshot.pointCount, 2);
  });

  test(
    'un calcul en erreur ne fait perdre aucun point du journal',
    () async {
      final r = recorder(tracker: LiveTracker.new); // domaine pas encore écrit : lève
      await r.start(Sport.run);
      await send(testPoint(0, 0));
      await send(testPoint(1, 3));
      expect(r.error, isA<UnimplementedError>());
      expect(RecordingJournal.read(journal)!.events, hasLength(2));
    },
    skip: _domainReady ? 'le domaine est écrit (S1)' : false,
  );
}

/// Vrai quand `LiveTracker` est écrit (après la fusion de S1).
final bool _domainReady = () {
  try {
    LiveTracker(Sport.run).add(testPoint(0, 0));
    return true;
  } on UnimplementedError {
    return false;
  }
}();
