/// Journal de l'enregistrement en cours (`recording.journal`).
///
/// Texte UTF-8, un événement par ligne, champs séparés par une espace :
///
/// ```text
/// sillage-journal 1 <sport> <pause auto 1|0> <départ, ms UTC>   (en-tête, version 1)
/// p <ms UTC> <lat> <lon> <altitude|-> <précision|->             (point GPS brut)
/// z <ms UTC>                                                     (pause manuelle)
/// r <ms UTC>                                                     (reprise)
/// ```
///
/// Chaque ligne est écrite dès l'événement (elle survit à un arrêt brutal de l'application) ;
/// le fichier est vidé sur disque (fsync) toutes les [journalSyncEvery] lignes et à chaque
/// pause ou reprise. Une dernière ligne incomplète est ignorée à la relecture. Rejouer les
/// événements dans un `LiveTracker` neuf redonne l'état de l'enregistrement.
library;

import 'dart:convert';
import 'dart:io';

import '../domain/domain.dart';

/// Version du format écrite dans l'en-tête.
const int journalFormatVersion = 1;

/// Nombre de lignes entre deux vidages sur disque.
const int journalSyncEvery = 10;

const _magic = 'sillage-journal';

/// En-tête du journal.
class JournalHeader {
  /// Crée un en-tête.
  const JournalHeader({required this.sport, required this.autoPause, required this.startedAt});

  /// Sport enregistré.
  final Sport sport;

  /// Pause automatique active.
  final bool autoPause;

  /// Appui sur Départ, en UTC.
  final DateTime startedAt;
}

/// Un événement du journal.
sealed class JournalEvent {
  const JournalEvent(this.time);

  /// Instant de l'événement, en UTC.
  final DateTime time;
}

/// Point GPS brut reçu.
class JournalPoint extends JournalEvent {
  /// Crée un événement point.
  JournalPoint(this.point) : super(point.time);

  /// Point reçu.
  final TrackPoint point;
}

/// Pause manuelle.
class JournalPause extends JournalEvent {
  /// Crée un événement pause.
  const JournalPause(super.time);
}

/// Reprise après une pause manuelle.
class JournalResume extends JournalEvent {
  /// Crée un événement reprise.
  const JournalResume(super.time);
}

/// Contenu relu d'un journal.
class JournalContent {
  /// Crée un contenu.
  const JournalContent(this.header, this.events);

  /// En-tête.
  final JournalHeader header;

  /// Événements, dans l'ordre d'écriture.
  final List<JournalEvent> events;

  /// Vrai si le dernier événement de pause n'a pas été suivi d'une reprise.
  bool get endsPaused {
    for (final e in events.reversed) {
      if (e is JournalPause) return true;
      if (e is JournalResume) return false;
    }
    return false;
  }

  /// Instant du dernier événement ; null s'il n'y en a pas.
  DateTime? get lastTime => events.isEmpty ? null : events.last.time;

  /// Rejoue les événements dans [tracker] (neuf, créé pour [header]).
  void replay(LiveTracker tracker) {
    for (final e in events) {
      switch (e) {
        case JournalPoint(:final point):
          tracker.add(point);
        case JournalPause(:final time):
          tracker.pause(time);
        case JournalResume(:final time):
          tracker.resume(time);
      }
    }
  }
}

/// Journal ouvert en écriture.
class RecordingJournal {
  RecordingJournal._(this.file, this._raf);

  /// Crée (ou écrase) le journal [file] avec [header].
  factory RecordingJournal.create(File file, JournalHeader header) {
    final raf = file.openSync(mode: FileMode.writeOnly);
    final journal = RecordingJournal._(file, raf);
    final autoPause = header.autoPause ? 1 : 0;
    final started = header.startedAt.millisecondsSinceEpoch;
    journal._line('$_magic $journalFormatVersion ${header.sport.name} $autoPause $started');
    journal.sync();
    return journal;
  }

  /// Rouvre un journal existant pour y ajouter des événements.
  factory RecordingJournal.append(File file) {
    final raf = file.openSync(mode: FileMode.append);
    final journal = RecordingJournal._(file, raf);
    // Une dernière ligne coupée par un arrêt brutal : on repart sur une ligne neuve.
    if (raf.lengthSync() > 0) {
      raf.setPositionSync(raf.lengthSync() - 1);
      final last = raf.readByteSync();
      raf.setPositionSync(raf.lengthSync());
      if (last != 0x0A) raf.writeStringSync('\n');
    }
    return journal;
  }

  /// Fichier du journal.
  final File file;

  final RandomAccessFile _raf;
  int _unsynced = 0;

  /// Ajoute un point brut.
  void point(TrackPoint p) {
    final ele = p.ele?.toString() ?? '-', accuracy = p.accuracy?.toString() ?? '-';
    _line('p ${p.time.millisecondsSinceEpoch} ${p.lat} ${p.lon} $ele $accuracy');
    if (++_unsynced >= journalSyncEvery) sync();
  }

  /// Ajoute une pause manuelle.
  void pause(DateTime at) {
    _line('z ${at.millisecondsSinceEpoch}');
    sync();
  }

  /// Ajoute une reprise.
  void resume(DateTime at) {
    _line('r ${at.millisecondsSinceEpoch}');
    sync();
  }

  /// Vide le journal sur disque.
  void sync() {
    _raf.flushSync();
    _unsynced = 0;
  }

  /// Ferme le journal (sans le supprimer).
  void close() {
    sync();
    _raf.closeSync();
  }

  void _line(String line) => _raf.writeStringSync('$line\n');

  /// Relit le journal [file] ; null s'il n'existe pas ou si son en-tête est illisible.
  static JournalContent? read(File file) {
    if (!file.existsSync()) return null;
    // Octets invalides (bloc non écrit lors d'une coupure) : la ligne devient illisible et est
    // ignorée comme une ligne coupée, au lieu de bloquer la reprise (S5, relecture S4 1.4).
    final text = utf8.decode(file.readAsBytesSync(), allowMalformed: true);
    final lines = const LineSplitter().convert(text);
    if (lines.isEmpty) return null;
    final head = lines.first.split(' ');
    if (head.length != 5 || head[0] != _magic || head[1] != '$journalFormatVersion') return null;
    final sport = Sport.values.where((s) => s.name == head[2]).firstOrNull;
    final started = int.tryParse(head[4]);
    if (sport == null || started == null) return null;
    final header = JournalHeader(sport: sport, autoPause: head[3] == '1', startedAt: _utc(started));
    final events = <JournalEvent>[];
    for (final line in lines.skip(1)) {
      final event = _parse(line.split(' '));
      if (event != null) events.add(event);
    }
    return JournalContent(header, events);
  }

  static JournalEvent? _parse(List<String> f) {
    final ms = f.length > 1 ? int.tryParse(f[1]) : null;
    if (ms == null) return null;
    switch (f[0]) {
      case 'z' when f.length == 2:
        return JournalPause(_utc(ms));
      case 'r' when f.length == 2:
        return JournalResume(_utc(ms));
      case 'p' when f.length == 6:
        final lat = double.tryParse(f[2]), lon = double.tryParse(f[3]);
        if (lat == null || lon == null) return null;
        return JournalPoint(
          TrackPoint(
            time: _utc(ms),
            lat: lat,
            lon: lon,
            ele: double.tryParse(f[4]),
            accuracy: double.tryParse(f[5]),
          ),
        );
    }
    return null;
  }

  static DateTime _utc(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}
