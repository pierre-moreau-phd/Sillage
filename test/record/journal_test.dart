import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/journal.dart';

import '../support/fake_domain.dart';
import '../support/fake_record.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sillage_journal_');
    file = File('${dir.path}/recording.journal');
  });
  tearDown(() => dir.delete(recursive: true));

  final header = JournalHeader(
    sport: Sport.hike,
    autoPause: false,
    startedAt: DateTime.utc(2026, 12, 1, 8, 59, 50),
  );

  test('écrit puis relit les événements à l’identique', () {
    final p1 = testPoint(0, 0);
    final p2 = TrackPoint(
      time: testPoint(1, 3).time,
      lat: 48.830001234567891,
      lon: 2.4200987654321,
    );
    RecordingJournal.create(file, header)
      ..point(p1)
      ..pause(DateTime.utc(2026, 12, 1, 9, 0, 0, 500))
      ..resume(DateTime.utc(2026, 12, 1, 9, 0, 1))
      ..point(p2)
      ..close();
    final content = RecordingJournal.read(file)!;
    expect(content.header.sport, Sport.hike);
    expect(content.header.autoPause, isFalse);
    expect(content.header.startedAt, header.startedAt);
    expect(content.events, hasLength(4));
    expect((content.events[0] as JournalPoint).point, p1);
    expect(content.events[1], isA<JournalPause>());
    expect(content.events[1].time, DateTime.utc(2026, 12, 1, 9, 0, 0, 500));
    expect((content.events[3] as JournalPoint).point, p2);
    expect(content.endsPaused, isFalse);
    expect(content.lastTime, p2.time);
  });

  test('chaque ligne est sur le disque sans fermeture (arrêt brutal)', () {
    final journal = RecordingJournal.create(file, header);
    for (var i = 0; i < 3; i++) {
      journal.point(testPoint(i, i * 3.0));
    }
    // Pas de close() : on relit comme après un arrêt brutal.
    expect(RecordingJournal.read(file)!.events, hasLength(3));
    journal.close();
  });

  test('dernière ligne coupée ignorée ; reprise sur une ligne neuve', () {
    RecordingJournal.create(file, header)
      ..point(testPoint(0, 0))
      ..pause(testPoint(1, 0).time)
      ..close();
    file.writeAsStringSync('p 17330412', mode: FileMode.append);
    final content = RecordingJournal.read(file)!;
    expect(content.events, hasLength(2));
    expect(content.endsPaused, isTrue);

    RecordingJournal.append(file)
      ..resume(testPoint(5, 0).time)
      ..point(testPoint(6, 3))
      ..close();
    final after = RecordingJournal.read(file)!;
    expect(after.events, hasLength(4));
    expect(after.endsPaused, isFalse);
  });

  test('octets invalides en fin de journal (coupure) : ligne ignorée, sortie reprise', () {
    // Relecture S4 1.4 : la lecture UTF-8 stricte levait une erreur et bloquait l'onglet.
    RecordingJournal.create(file, header)
      ..point(testPoint(0, 0))
      ..point(testPoint(1, 3))
      ..close();
    file.writeAsBytesSync([0xFF, 0xFE, 0x00, 0x41], mode: FileMode.append);
    expect(RecordingJournal.read(file)!.events, hasLength(2));
    file.writeAsBytesSync(List.filled(4096, 0), mode: FileMode.append);
    expect(RecordingJournal.read(file)!.events, hasLength(2));
  });

  test('absent, vide ou d’un autre format : rien à reprendre', () {
    expect(RecordingJournal.read(file), isNull);
    file.writeAsStringSync('');
    expect(RecordingJournal.read(file), isNull);
    file.writeAsStringSync('autre-chose 1 run 1 0\n');
    expect(RecordingJournal.read(file), isNull);
    file.writeAsStringSync('sillage-journal 2 run 1 0\n');
    expect(RecordingJournal.read(file), isNull);
  });

  test('rejouer donne le même état que les appels d’origine', () {
    final live = FakeTracker(Sport.run);
    final journal = RecordingJournal.create(file, header);
    void point(TrackPoint p) {
      journal.point(p);
      live.add(p);
    }

    point(testPoint(0, 0));
    point(testPoint(1, 3));
    live.pause(testPoint(2, 3).time);
    journal.pause(testPoint(2, 3).time);
    point(testPoint(3, 50)); // ignoré : en pause
    live.resume(testPoint(10, 3).time);
    journal.resume(testPoint(10, 3).time);
    point(testPoint(11, 6));
    journal.close();

    final replayed = FakeTracker(Sport.run);
    RecordingJournal.read(file)!.replay(replayed);
    expect(replayed.snapshot, live.snapshot);
    expect(replayed.points, live.points);
    expect(replayed.pauses, live.pauses);
  });
}
