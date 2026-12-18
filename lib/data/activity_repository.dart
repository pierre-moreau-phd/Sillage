/// Activités : liste, lecture, écriture, renommage, suppression.
library;

import 'dart:async';

import '../domain/domain.dart';
import 'prepare.dart';
import 'rows.dart';
import 'settings_repository.dart';
import 'store.dart';

/// Écart maximal entre deux départs pour qu'une activité importée soit un doublon (même sport).
const duplicateTolerance = Duration(seconds: 60);

/// Activités enregistrées et importées.
///
/// Ligne `activities` (résumé + statistiques en JSON) et tracé `tracks/<id>.trk` par activité.
class ActivityRepository {
  /// Activités de [store] ; [settings] donne la pause automatique pour les statistiques.
  ///
  /// [stats], [efforts] et [worker] sont remplaçables dans les tests.
  ActivityRepository(
    this.store,
    this.settings, {
    StatsFunction stats = computeStats,
    EffortsFunction efforts = findEfforts,
    Worker worker = runInIsolate,
  }) : _stats = stats,
       _efforts = efforts,
       _worker = worker;

  /// Données de l'application.
  final SillageStore store;

  /// Réglages (pause automatique).
  final SettingsRepository settings;

  final StatsFunction _stats;
  final EffortsFunction _efforts;
  final Worker _worker;
  final _changes = StreamController<void>.broadcast();

  /// Un événement à chaque changement (ajout, renommage, suppression, import, restauration).
  Stream<void> get changes => _changes.stream;

  /// Signale un changement fait ailleurs (import groupé, restauration).
  void notifyChanged() => _changes.add(null);

  /// Résumés de toutes les activités, de la plus récente à la plus ancienne.
  Future<List<ActivitySummary>> list() async {
    final rows = await store.db.query(
      'activities',
      columns: summaryColumns,
      orderBy: 'start DESC, id',
    );
    return [for (final r in rows) summaryFromRow(r)];
  }

  /// Nombre d'activités.
  Future<int> count() async {
    final rows = await store.db.rawQuery('SELECT COUNT(*) AS n FROM activities');
    return rows.first['n']! as int;
  }

  /// Activité [id] avec son tracé ; null si elle n'existe pas.
  Future<Activity?> load(String id) async {
    final rows = await store.db.query('activities', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return activityFromRow(rows.first, await store.tracks.read(id));
  }

  /// Statistiques rangées de [id] ; null si elle n'existe pas.
  Future<ActivityStats?> stats(String id) async {
    final rows = await store.db.query(
      'activities',
      columns: ['stats'],
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : statsFromRow(rows.first);
  }

  /// Analyse détaillée de [a], calculée hors du fil de l'interface avec la pause automatique de
  /// ses statistiques (le réglage, pour une sortie rangée avant qu'elle soit retenue).
  Future<ActivityInsights> insights(Activity a) async {
    final rows = await store.db.query(
      'activities',
      columns: ['auto_pause'],
      where: 'id = ?',
      whereArgs: [a.id],
    );
    final stored = rows.firstOrNull?['auto_pause'] as int?;
    return _insightsTask(_worker, a, stored == null ? await settings.autoPause() : stored == 1);
  }

  /// Passages de l'activité [id] sur les segments, dans l'ordre du temps.
  Future<List<SegmentEffort>> efforts(String id) async {
    final rows = await store.db.query(
      'segment_efforts',
      where: 'activity_id = ?',
      whereArgs: [id],
      orderBy: 'start',
    );
    return [for (final r in rows) effortFromRow(r)];
  }

  /// Enregistre [a] (ajout, ou remplacement si l'identifiant existe) : tracé, statistiques
  /// et passages sur les segments existants. Pause automatique : [autoPause] (celle de
  /// l'enregistrement, lue dans son journal), sinon le réglage ; rangée avec l'activité.
  ///
  /// Le calcul se fait hors du fil de l'interface. Rend le résumé rangé.
  Future<ActivitySummary> save(Activity a, {bool? autoPause}) async {
    final prepared = await prepare(a, autoPause: autoPause);
    await commit(prepared);
    return ActivitySummary.of(prepared.activity, prepared.stats);
  }

  /// Prépare [a] sans l'écrire (voir `prepareActivity`) ; sert aussi à l'import.
  Future<PreparedActivity> prepare(Activity a, {bool? autoPause}) async {
    final context = await preparationContext();
    final used = autoPause == null ? context : PreparationContext(autoPause, context.segments);
    return _prepareTask(_worker, a, used, _stats, _efforts);
  }

  /// Ce que la préparation d'une activité doit savoir : pause automatique et segments.
  Future<PreparationContext> preparationContext() async {
    final rows = await store.db.query('segments');
    return PreparationContext(await settings.autoPause(), [
      for (final r in rows) segmentFromRow(r),
    ]);
  }

  /// Écrit une activité préparée : tracé (atomique) puis ligne et passages (transaction).
  ///
  /// [notify] faux : l'appelant signale lui-même la fin d'un lot ([notifyChanged]).
  Future<void> commit(PreparedActivity p, {bool notify = true}) =>
      store.lock.run(() => _commit(p, notify: notify));

  Future<void> _commit(PreparedActivity p, {required bool notify}) async {
    final a = p.activity;
    await store.tracks.write(a.id, p.track);
    await store.db.transaction((txn) async {
      await txn.delete('segment_efforts', where: 'activity_id = ?', whereArgs: [a.id]);
      await txn.delete('activities', where: 'id = ?', whereArgs: [a.id]);
      await txn.insert('activities', activityRow(a, p.stats, autoPause: p.autoPause));
      for (final e in p.efforts) {
        await txn.insert('segment_efforts', effortRow(e));
      }
    });
    if (notify) _changes.add(null);
  }

  /// Vrai si une activité de [sport] (de n'importe quel sport si null) part à moins de
  /// [duplicateTolerance] de [start].
  Future<bool> hasDuplicate(Sport? sport, DateTime start) async {
    final ms = toMillis(start), tolerance = duplicateTolerance.inMilliseconds;
    final rows = await store.db.rawQuery(
      'SELECT 1 FROM activities WHERE ${sport == null ? '' : 'sport = ? AND '}'
      'start BETWEEN ? AND ? LIMIT 1',
      [?sport?.name, ms - tolerance, ms + tolerance],
    );
    return rows.isNotEmpty;
  }

  /// Renomme l'activité [id].
  Future<void> rename(String id, String name) async {
    await store.lock.run(
      () => store.db.update('activities', {'name': name}, where: 'id = ?', whereArgs: [id]),
    );
    _changes.add(null);
  }

  /// Supprime l'activité [id], ses passages et son tracé.
  Future<void> delete(String id) async {
    await store.lock.run(() async {
      await store.db.transaction((txn) async {
        await txn.delete('segment_efforts', where: 'activity_id = ?', whereArgs: [id]);
        await txn.delete('activities', where: 'id = ?', whereArgs: [id]);
      });
      await store.tracks.delete(id);
    });
    _changes.add(null);
  }
}

/// Réglage et segments utiles à la préparation d'une activité.
class PreparationContext {
  /// Crée un contexte.
  const PreparationContext(this.autoPause, this.segments);

  /// Pause automatique pour les statistiques.
  final bool autoPause;

  /// Segments existants (tous sports).
  final List<Segment> segments;
}

Future<ActivityInsights> _insightsTask(Worker worker, Activity a, bool autoPause) =>
    worker(() => computeInsights(a, autoPause: autoPause));

/// Construit la tâche hors de toute instance : la fermeture ne capture que des données
/// transmissibles à un autre isolat.
Future<PreparedActivity> _prepareTask(
  Worker worker,
  Activity a,
  PreparationContext context,
  StatsFunction stats,
  EffortsFunction efforts,
) => worker(
  () => prepareActivity(
    a,
    autoPause: context.autoPause,
    segments: context.segments,
    stats: stats,
    efforts: efforts,
  ),
);
