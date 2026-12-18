/// Import de tout l'historique Garmin, demandé par un geste (Réglages › Garmin).
///
/// Sans curseur : ce qui reste à importer = la liste de Garmin moins les sorties déjà rangées.
/// Un import coupé (réseau, limite de débit, application fermée) reprend donc où il en était.
library;

import '../garmin_outings.dart';
import '../import_report.dart';
import '../importer.dart';
import 'garmin_activity.dart';
import 'garmin_api.dart';
import 'garmin_complete.dart';
import 'garmin_import.dart';
import 'garmin_session.dart';
import 'garmin_status.dart';
import 'key_vault.dart';

/// Import de l'historique : un à la fois, sortie par sortie, la plus récente d'abord.
class GarminHistory {
  /// Crée l'import ; [onChange] est appelé à chaque avancée.
  GarminHistory(this.session, this.vault, this.importer, this.onChange);

  /// Appels authentifiés, horloge et attente, partagés avec la synchro.
  final GarminSession session;

  /// Coffre de la clé.
  final KeyVault vault;

  /// Import des fichiers.
  final ActivityImporter importer;

  /// Avancée.
  final void Function() onChange;

  /// Écart minimal entre deux téléchargements : Garmin a répondu 429 vers 100 par minute
  /// (mesuré le 18-12-2026).
  static const pace = Duration(seconds: 1);

  /// Taille d'une page de la liste, pages au plus : tout un compte.
  static const pageSize = 100, maxPages = 100;

  /// Attente après un 429 sans `Retry-After`, et nombre de nouveaux essais.
  static const pause = Duration(minutes: 1), retries = 3;

  /// Départ de la recherche : avant toute montre GPS de Garmin reliée à Connect.
  static final origin = DateTime(2000);

  bool _stopped = false;
  Future<GarminSyncResult>? _running;

  /// Import en cours.
  bool get running => _running != null;

  /// Avancée : sorties traitées sur le total ; null avant de connaître la liste.
  (int done, int total)? progress;

  /// Arrête avant la sortie suivante ; ce qui est importé reste.
  void stop() => _stopped = true;

  /// Importe ce qui manque ; un appel pendant un import rend celui en cours.
  Future<GarminSyncResult> run({required DefaultName defaultName}) {
    final current = _running;
    if (current != null) return current;
    _stopped = false;
    final run = _guarded(defaultName).whenComplete(() {
      _running = null;
      progress = null;
      onChange();
    });
    _running = run;
    onChange();
    return run;
  }

  Future<GarminSyncResult> _guarded(DefaultName defaultName) async {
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
      final key = await vault.read();
      if (key == null) return const GarminSyncResult(GarminSyncOutcome.noKey);
      final retryAt = (await session.status.read()).retryAt;
      if (retryAt != null && session.now().isBefore(retryAt)) {
        return const GarminSyncResult(GarminSyncOutcome.waiting, error: GarminError.rateLimited);
      }
      // Une restauration rouvre la base : la liste à importer ne vaut plus.
      final db = importer.activities.store.db;
      final todo = await _missing(key);
      for (final (i, a) in todo.indexed) {
        progress = (i, todo.length);
        onChange();
        if (_stopped || !identical(importer.activities.store.db, db)) break;
        final began = session.now();
        final report = await _patient(
          () => importGarminOuting(session, importer, key, a, defaultName),
        );
        added += report.imported.length;
        skipped += report.skipped.length;
        for (final issue in report.issues) {
          issue.kind == ImportIssueKind.noTrack ? noTrack++ : issues.add(issue);
        }
        await session.status.setHistory(session.now(), left: todo.length - i - 1);
        final spent = session.now().difference(began);
        if (i < todo.length - 1 && spent < pace) await session.wait(pace - spent);
      }
      if (todo.isEmpty) await session.status.setHistory(session.now(), left: 0);
      return result(GarminSyncOutcome.done);
    } on GarminException catch (e) {
      if (e.error == GarminError.keyRefused) session.forget();
      final limited = e.error == GarminError.rateLimited;
      await session.status.failed(
        e.error,
        session.now(),
        retryAt: limited ? session.now().add(e.retryAfter ?? const Duration(minutes: 15)) : null,
      );
      return result(GarminSyncOutcome.failed, e.error);
    } on Object {
      await session.status.failed(GarminError.local, session.now()).catchError((Object _) {});
      return result(GarminSyncOutcome.failed, GarminError.local);
    }
  }

  /// Activités avec tracé absentes de Sillage, de la plus récente à la plus ancienne.
  Future<List<GarminActivity>> _missing(String key) async {
    final listed = await _patient(
      () => session.listSince(key, origin, pageSize: pageSize, maxPages: maxPages),
    );
    final stored = {
      for (final o in await importer.activities.garminOutings())
        ?matchingActivity(o.start, listed)?.id,
    };
    final missing = <GarminActivity>[];
    for (final a in listed.reversed) {
      if (a.hasTrack == false || stored.contains(a.id)) continue;
      // Même sortie venue d'ailleurs (archive, enregistrée au téléphone) : départ à 60 s près.
      if (a.sport != null && await importer.activities.hasDuplicate(a.sport, a.start)) continue;
      missing.add(a);
    }
    return missing;
  }

  /// Appelle [request] ; limite de débit : attend, puis réessaie [retries] fois au plus.
  Future<T> _patient<T>(Future<T> Function() request) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await request();
      } on GarminException catch (e) {
        final delay = e.retryAfter ?? pause;
        if (e.error != GarminError.rateLimited || attempt >= retries || _stopped) rethrow;
        if (delay > pause * 5) rethrow;
        await session.wait(delay);
      }
    }
  }
}
