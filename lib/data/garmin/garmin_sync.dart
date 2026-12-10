/// Synchronisation des sorties Garmin (décision 003) : clé du coffre → jeton de 24 h gardé en
/// mémoire → liste des activités depuis le curseur → fichier de chacune → `ActivityImporter`.
library;

import 'dart:async';

import '../../domain/domain.dart' show ActivitySource, FileFormatException;
import '../import_report.dart';
import '../importer.dart';
import 'garmin_activity.dart';
import 'garmin_api.dart';
import 'garmin_session.dart';
import 'garmin_status.dart';
import 'key_vault.dart';

export 'garmin_status.dart' show GarminSyncOutcome, GarminSyncResult;

/// Synchronisation Garmin : une à la fois, jamais bloquante pour l'interface.
class GarminSync {
  /// Crée la synchronisation ; horloge et attente remplaçables dans les tests.
  GarminSync({
    required GarminApi api,
    required this.vault,
    required this.status,
    required this.importer,
    DateTime Function()? now,
    Future<void> Function(Duration)? wait,
  }) : _now = now ?? DateTime.now,
       _session = GarminSession(
         api,
         status,
         now: now ?? DateTime.now,
         wait: wait ?? Future<void>.delayed,
       );

  /// Coffre de la clé.
  final KeyVault vault;

  /// État rangé dans les réglages.
  final GarminStatusStore status;

  /// Import des fichiers téléchargés.
  final ActivityImporter importer;

  final DateTime Function() _now;
  final GarminSession _session;

  /// Première synchro : les sorties des 30 derniers jours (l'historique passe par l'archive).
  static const firstWindow = Duration(days: 30);

  /// Recouvrement de la liste avant le curseur : une sortie arrivée en retard sur Garmin
  /// (jusqu'à 7 jours) est encore vue.
  static const lateWindow = Duration(days: 7);

  /// À l'ouverture, pas de nouvelle synchro moins de 15 min après la précédente.
  static const minInterval = Duration(minutes: 15);

  /// 429 sans `Retry-After` : nouvel essai après 15 min.
  static const defaultBackoff = Duration(minutes: 15);

  /// Taille d'une page de la liste, pages au plus, fichiers téléchargés au plus par synchro.
  static const pageSize = 20, maxPages = 10, maxDownloads = 50;

  Future<GarminSyncResult>? _running;
  final _changes = StreamController<void>.broadcast();

  /// Un événement à chaque changement (début, fin, clé, expiration).
  Stream<void> get changes => _changes.stream;

  /// Une synchronisation est en cours.
  bool get running => _running != null;

  /// Sorties refusées par la dernière synchro de cette session (raisons à montrer).
  List<ImportIssue> lastIssues = const [];

  /// Une clé est rangée.
  ///
  /// Coffre illisible (clé de chiffrement perdue après une restauration du téléphone…) : faux,
  /// pour que les écrans s'affichent et qu'une nouvelle clé puisse remplacer l'ancienne
  /// (relecture S4 5.2).
  Future<bool> hasKey() async {
    try {
      return (await vault.read()) != null;
    } on Object {
      return false;
    }
  }

  /// Synchronise si une clé est rangée, si la dernière synchro réussie a plus de 15 min et si
  /// la clé n'a pas été refusée (il faut alors la changer) ; sinon ne fait rien (null).
  Future<GarminSyncResult?> syncIfDue({required DefaultName defaultName}) async {
    if (!await hasKey()) return null;
    final s = await status.read();
    final last = s.lastSync;
    if (s.error == GarminError.keyRefused) return null;
    if (last != null && _now().difference(last) < minInterval) return null;
    return sync(defaultName: defaultName);
  }

  /// Synchronise maintenant ; un appel pendant une synchro rend celle en cours. Ne démarre pas
  /// pendant une restauration ou un import (verrou des données occupé) : rend `busy`.
  Future<GarminSyncResult> sync({required DefaultName defaultName}) {
    final current = _running;
    if (current != null) return current;
    final run = importer.activities.store.lock
        .tryRun(() => _guarded(defaultName))
        .then((r) => r ?? const GarminSyncResult(GarminSyncOutcome.busy))
        .then((r) {
          if (r.outcome == GarminSyncOutcome.done || r.outcome == GarminSyncOutcome.failed) {
            lastIssues = r.issues;
          }
          return r;
        })
        .whenComplete(() {
          _running = null;
          _changes.add(null);
        });
    _running = run;
    _changes.add(null);
    return run;
  }

  /// Vérifie [newKey] (ou la clé rangée si null) en l'échangeant contre un jeton ; une nouvelle
  /// clé n'est rangée qu'acceptée. Lève [GarminException] si elle est refusée ou injoignable.
  Future<GarminToken> verify([String? newKey]) async {
    final key = newKey?.trim() ?? await vault.read();
    if (key == null || key.isEmpty) throw const GarminException(GarminError.keyRefused);
    final GarminToken token;
    try {
      token = await _session.exchange(key);
    } on GarminException catch (e) {
      if (newKey == null) await status.failed(e.error, _now());
      _changes.add(null);
      rethrow;
    }
    if (newKey != null) await vault.write(key);
    await status.clearError();
    _changes.add(null);
    return token;
  }

  /// Retire la clé du coffre et oublie jeton, erreur et expiration (le curseur reste). Une
  /// synchro en cours s'arrête avant la sortie suivante (relecture S4 5.7).
  Future<void> removeKey() async {
    _keyGeneration++;
    await vault.delete();
    _session.forget();
    await status.clearError();
    await status.setKeyExpiry(null, fromApi: false);
    _changes.add(null);
  }

  /// Retient la date d'expiration indiquée par Pierre (l'API ne la donne pas toujours).
  Future<void> setKeyExpiry(DateTime day) async {
    await status.setKeyExpiry(day, fromApi: false);
    _changes.add(null);
  }

  /// Expiration à annoncer aujourd'hui : clé rangée qui expire dans 14 jours au plus (ou a
  /// expiré), une fois par jour. Null sinon.
  Future<DateTime?> expiryToWarn() async {
    final expiry = (await status.read()).keyExpiry;
    final now = _now();
    if (expiry == null || expiry.difference(now) > const Duration(days: 14)) return null;
    if (!await hasKey()) return null;
    final local = now.toLocal();
    final day = '${local.year}-${local.month}-${local.day}';
    if (await status.warnedOn() == day) return null;
    await status.setWarnedOn(day);
    return expiry;
  }

  /// Change à chaque clé retirée : la synchro en cours s'arrête.
  int _keyGeneration = 0;

  Future<GarminSyncResult> _run(DefaultName defaultName) async {
    final generation = _keyGeneration;
    final key = await vault.read();
    if (key == null) return const GarminSyncResult(GarminSyncOutcome.noKey);
    final now = _now();
    final retryAt = (await status.read()).retryAt;
    if (retryAt != null && now.isBefore(retryAt)) {
      return const GarminSyncResult(GarminSyncOutcome.waiting, error: GarminError.rateLimited);
    }
    var added = 0, skipped = 0, noTrack = 0;
    final issues = <ImportIssue>[];
    GarminSyncResult result(GarminSyncOutcome outcome, [GarminError? e]) => GarminSyncResult(
      outcome,
      added: added,
      skipped: skipped,
      noTrack: noTrack,
      issues: issues,
      error: e,
    );
    try {
      final cursor = await status.cursor();
      // Depuis le curseur − 7 jours (sortie arrivée en retard sur Garmin) ; les doublons écartent
      // celles déjà rangées. Un jour de marge en plus : le jour de départ de l'API est local.
      final from = cursor == null
          ? now.toUtc().subtract(firstWindow)
          : DateTime.fromMillisecondsSinceEpoch(cursor, isUtc: true).subtract(lateWindow);
      final listed = await _session.listSince(
        key,
        from.subtract(const Duration(days: 1)).toLocal(),
        pageSize: pageSize,
        maxPages: maxPages,
      );
      final todo = [
        for (final a in listed)
          if (!a.start.isBefore(from)) a,
      ];
      // Dans le recouvrement : ni déjà traitées (identifiant retenu), ni déjà rangées (doublon).
      final seen = await status.seen();
      final again = [
        for (final a in todo)
          if (seen.containsKey(a.id) ||
              (cursor != null && a.start.millisecondsSinceEpoch <= cursor && a.hasTrack == false))
            a,
      ];
      todo.removeWhere(again.contains);
      for (final a in [...todo]) {
        final old = cursor != null && a.start.millisecondsSinceEpoch <= cursor;
        if (old && await importer.activities.hasDuplicate(a.sport, a.start)) {
          todo.remove(a);
          seen[a.id] = a.start.millisecondsSinceEpoch;
        }
      }
      for (final a in todo.take(maxDownloads)) {
        if (_keyGeneration != generation) return result(GarminSyncOutcome.noKey);
        if (a.hasTrack == false) {
          noTrack++; // `hasPolyline` faux : rien à télécharger
        } else {
          final report = await _importOne(key, a, defaultName);
          added += report.imported.length;
          skipped += report.skipped.length;
          for (final issue in report.issues) {
            // Séance sans GPS (musculation, tapis) : ignorée, pas refusée.
            if (issue.kind == ImportIssueKind.noTrack) {
              noTrack++;
            } else {
              issues.add(issue);
            }
          }
        }
        seen[a.id] = a.start.millisecondsSinceEpoch;
        final latest = await status.cursor();
        if (latest == null || a.start.millisecondsSinceEpoch > latest) {
          await status.setCursor(a.start.millisecondsSinceEpoch);
        }
        await status.setSeen(seen, from.millisecondsSinceEpoch);
      }
      await status.setSeen(seen, from.millisecondsSinceEpoch);
      if (_keyGeneration != generation) return result(GarminSyncOutcome.noKey);
      await status.succeeded(_now(), added: added, noTrack: noTrack, failed: issues.length);
      return result(GarminSyncOutcome.done);
    } on GarminException catch (e) {
      final wait = e.error == GarminError.rateLimited ? (e.retryAfter ?? defaultBackoff) : null;
      if (e.error == GarminError.keyRefused) _session.forget();
      await status.failed(e.error, _now(), retryAt: wait == null ? null : _now().add(wait));
      return result(GarminSyncOutcome.failed, e.error);
    }
  }

  /// [_run] dont tout autre échec (base, disque, coffre) est rangé comme une erreur Garmin, pas
  /// lancé à l'écran (relecture S4 5.6).
  Future<GarminSyncResult> _guarded(DefaultName defaultName) async {
    try {
      return await _run(defaultName);
    } on Object {
      await status.failed(GarminError.local, _now()).catchError((Object _) {});
      return const GarminSyncResult(GarminSyncOutcome.failed, error: GarminError.local);
    }
  }

  /// Télécharge et importe une activité ; un fichier absent ou illisible devient une erreur du
  /// rapport (le curseur avance quand même : on ne bute pas sur elle à chaque synchro).
  Future<ImportReport> _importOne(String key, GarminActivity a, DefaultName defaultName) async {
    final label = a.name ?? ''; // sans nom : l'écran la nomme (relecture S4 6.1)
    ImportReport refused(ImportIssue issue) =>
        ImportReport(imported: const [], skipped: const [], issues: [issue]);
    try {
      final download = await _session.call(key, (t) => _session.api.download(t, a.id));
      final file = garminActivityFile(a.id, download);
      return await importer.importBytes(
        file.name,
        file.bytes,
        label: label,
        name: a.name,
        sport: a.sport,
        source: ActivitySource.garmin,
        defaultName: defaultName,
      );
    } on FileFormatException catch (e) {
      return refused(ImportIssue(label, ImportIssueKind.invalid, e.message, e.error));
    } on GarminException catch (e) {
      if (e.error != GarminError.notFound) rethrow;
      return refused(ImportIssue(label, ImportIssueKind.unavailable));
    }
  }
}
