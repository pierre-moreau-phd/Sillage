/// Segments et passages.
library;

import 'dart:async';
import 'dart:io';

import '../domain/domain.dart';
import 'prepare.dart';
import 'rows.dart';
import 'store.dart';
import 'track_codec.dart';

/// Signature de `segmentFromActivity` (remplaçable dans les tests).
typedef SegmentFunction = Segment Function(Activity a, int startIndex, int endIndex, String name);

/// Segments créés par l'utilisateur et leurs passages.
class SegmentRepository {
  /// Segments de [store] ; [fromActivity], [efforts] et [worker] remplaçables dans les tests.
  SegmentRepository(
    this.store, {
    SegmentFunction fromActivity = segmentFromActivity,
    EffortsFunction efforts = findEfforts,
    Worker worker = runInIsolate,
  }) : _fromActivity = fromActivity,
       _efforts = efforts,
       _worker = worker;

  /// Données de l'application.
  final SillageStore store;

  final SegmentFunction _fromActivity;
  final EffortsFunction _efforts;
  final Worker _worker;
  final _changes = StreamController<void>.broadcast();

  /// Un événement à chaque changement (création, renommage, suppression, restauration).
  Stream<void> get changes => _changes.stream;

  /// Signale un changement fait ailleurs (restauration, passages ajoutés par un import).
  void notifyChanged() => _changes.add(null);

  /// Crée un segment sur les points [startIndex] à [endIndex] de [a], puis cherche ses
  /// passages dans toutes les activités du même sport (hors du fil de l'interface).
  Future<Segment> create(Activity a, int startIndex, int endIndex, String name) async {
    final segment = _fromActivity(a, startIndex, endIndex, name);
    await store.lock.run(() => _store(segment));
    _changes.add(null);
    return segment;
  }

  Future<void> _store(Segment segment) async {
    final rows = await store.db.query(
      'activities',
      columns: ['id', 'sport', 'name', 'start', 'source', 'pauses'],
      where: 'sport = ?',
      whereArgs: [segment.sport.name],
    );
    final jobs = [
      for (final r in rows)
        (row: Map<String, Object?>.of(r), path: store.tracks.file(r['id']! as String).path),
    ];
    final found = await _searchTask(_worker, segment, jobs, _efforts);
    await store.db.transaction((txn) async {
      await txn.insert('segments', segmentRow(segment, DateTime.now().toUtc()));
      for (final e in found) {
        await txn.insert('segment_efforts', effortRow(e));
      }
    });
  }

  /// Tous les segments, par nom.
  Future<List<Segment>> list() async {
    final rows = await store.db.query('segments', orderBy: 'name COLLATE NOCASE, id');
    return [for (final r in rows) segmentFromRow(r)];
  }

  /// Segment [id] ; null s'il n'existe pas.
  Future<Segment?> get(String id) async {
    final rows = await store.db.query('segments', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : segmentFromRow(rows.first);
  }

  /// Passages sur le segment [segmentId], du plus rapide au plus lent (classement) ; à égalité,
  /// le plus ancien d'abord.
  Future<List<SegmentEffort>> efforts(String segmentId) async {
    final rows = await store.db.query(
      'segment_efforts',
      where: 'segment_id = ?',
      whereArgs: [segmentId],
      orderBy: 'seconds, start',
    );
    return [for (final r in rows) effortFromRow(r)];
  }

  /// Renomme le segment [id].
  Future<void> rename(String id, String name) async {
    await store.lock.run(
      () => store.db.update('segments', {'name': name}, where: 'id = ?', whereArgs: [id]),
    );
    _changes.add(null);
  }

  /// Supprime le segment [id] et ses passages.
  Future<void> delete(String id) async {
    await store.lock.run(
      () => store.db.transaction((txn) async {
        await txn.delete('segment_efforts', where: 'segment_id = ?', whereArgs: [id]);
        await txn.delete('segments', where: 'id = ?', whereArgs: [id]);
      }),
    );
    _changes.add(null);
  }
}

/// Recherche des passages hors de toute instance (fermeture transmissible à un isolat) : lit
/// chaque tracé, reconstruit l'activité, cherche les passages. Un tracé illisible est ignoré.
Future<List<SegmentEffort>> _searchTask(
  Worker worker,
  Segment segment,
  List<({Map<String, Object?> row, String path})> jobs,
  EffortsFunction efforts,
) => worker(() {
  final found = <SegmentEffort>[];
  for (final job in jobs) {
    final List<TrackPoint> points;
    try {
      points = decodeTrack(File(job.path).readAsBytesSync());
    } on FileSystemException {
      continue;
    } on FormatException {
      continue;
    }
    if (points.isEmpty) continue;
    found.addAll(efforts(segment, activityFromRow(job.row, points)));
  }
  return found;
});
