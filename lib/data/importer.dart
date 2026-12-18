/// Import de fichiers d'activité (GPX, TCX, FIT, compressés ou non) et de l'archive Strava.
library;

import 'dart:io';
import 'dart:typed_data';

import '../domain/domain.dart';
import 'activity_repository.dart';
import 'garmin_outings.dart';
import 'import_report.dart';
import 'prepare.dart';

/// Signature de `parseActivityFile` (remplaçable dans les tests) : [sport] remplace celui du
/// fichier, avant le nettoyage du tracé (seuils du bon sport).
typedef ParseFunction = Activity Function(String fileName, Uint8List bytes, {Sport? sport});

/// Signature de `parseStravaActivitiesCsv` (remplaçable dans les tests).
typedef CsvFunction = List<StravaArchiveEntry> Function(String csv);

/// Nom proposé pour une activité sans nom (fourni par l'interface, en français).
typedef DefaultName = String Function(Activity a);

/// Importe des activités dans [activities].
///
/// Chaque fichier est lu, décodé et préparé (statistiques, passages) dans un autre isolat ;
/// l'interface reste fluide pendant un gros import. Doublons : même sport et départ à 60 s
/// près d'une activité présente (ou importée plus tôt dans le même lot) → ignorés.
class ActivityImporter {
  /// Crée un importateur ; lecteurs, calculs et [worker] remplaçables dans les tests.
  ActivityImporter(
    this.activities, {
    ParseFunction parse = parseActivityFile,
    CsvFunction parseCsv = parseStravaActivitiesCsv,
    StatsFunction stats = computeStats,
    EffortsFunction efforts = findEfforts,
    Worker worker = runInIsolate,
  }) : _parse = parse,
       _parseCsv = parseCsv,
       _stats = stats,
       _efforts = efforts,
       _worker = worker;

  /// Activités de destination.
  final ActivityRepository activities;

  final ParseFunction _parse;
  final CsvFunction _parseCsv;
  final StatsFunction _stats;
  final EffortsFunction _efforts;
  final Worker _worker;

  /// Importe des fichiers isolés. Nom : celui du fichier s'il en a un, sinon [defaultName].
  /// Sous le verrou des données (`SillageStore.lock`), comme les deux autres imports.
  Future<ImportReport> importFiles(
    List<File> files, {
    required DefaultName defaultName,
    ImportProgress? onProgress,
  }) => _locked(() => _importFiles(files, defaultName, onProgress));

  Future<T> _locked<T>(Future<T> Function() task) => activities.store.lock.run(task);

  Future<ImportReport> _importFiles(
    List<File> files,
    DefaultName defaultName,
    ImportProgress? onProgress,
  ) async {
    final report = _ReportBuilder();
    final context = await activities.preparationContext();
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final result = await _importTask(_worker, file.path, name, context, _parse, _stats, _efforts);
      await _finish(report, name, result, defaultName);
      onProgress?.call(report.done, files.length);
    }
    return report.build(activities);
  }

  /// Importe le contenu [bytes] d'un fichier nommé [fileName] (l'extension choisit le lecteur),
  /// venu d'ailleurs que le disque (sortie Garmin). [name] et [sport], s'ils sont donnés,
  /// remplacent ceux du fichier ; [label] le désigne dans le rapport.
  Future<ImportReport> importBytes(
    String fileName,
    Uint8List bytes, {
    required String label,
    String? name,
    Sport? sport,
    String? source,
    double? vo2max,
    required DefaultName defaultName,
  }) => _locked(() async {
    final report = _ReportBuilder();
    final context = await activities.preparationContext();
    final result = await _importTask(
      _worker,
      '',
      fileName,
      context,
      _parse,
      _stats,
      _efforts,
      sport: sport,
      name: name,
      source: source,
      vo2max: vo2max,
      bytes: bytes,
    );
    await _finish(report, label, result, defaultName);
    return report.build(activities);
  });

  /// Relit le fichier d'origine [bytes] de la sortie Garmin [old], déjà rangée : tracé,
  /// statistiques et chiffres de la montre sont remplacés ; identifiant, nom, sport et pause
  /// automatique restent. Faux si le fichier ne se lit pas (la sortie ne change pas). Ne
  /// signale pas le changement (`ActivityRepository.notifyChanged`, à la fin du lot).
  Future<bool> reimport(StoredOuting old, String fileName, Uint8List bytes, {double? vo2max}) =>
      _locked(() async {
        final context = await activities.preparationContext();
        final result = await _importTask(
          _worker,
          '',
          fileName,
          PreparationContext(old.autoPause ?? context.autoPause, context.segments),
          _parse,
          _stats,
          _efforts,
          id: old.id,
          sport: old.sport,
          name: old.name,
          source: ActivitySource.garmin,
          vo2max: vo2max,
          bytes: bytes,
        );
        final prepared = result.prepared;
        if (prepared != null) await activities.commit(prepared, notify: false);
        return prepared != null;
      });

  /// Importe le dossier d'archive Strava [root] : `activities.csv` et les fichiers qu'il cite.
  /// Nom et sport viennent du CSV ; [defaultName] sert si le nom est vide.
  Future<ImportReport> importStravaArchive(
    Directory root, {
    required DefaultName defaultName,
    ImportProgress? onProgress,
  }) => _locked(() => _importStravaArchive(root, defaultName, onProgress));

  Future<ImportReport> _importStravaArchive(
    Directory root,
    DefaultName defaultName,
    ImportProgress? onProgress,
  ) async {
    final report = _ReportBuilder();
    final List<StravaArchiveEntry> entries;
    try {
      final csv = await File('${root.path}/activities.csv').readAsString();
      entries = _parseCsv(csv);
      for (final name in stravaRowsWithoutFile(csv)) {
        report.issues.add(ImportIssue(name, ImportIssueKind.noFile));
      }
    } on FileSystemException catch (e) {
      report.issues.add(ImportIssue('activities.csv', ImportIssueKind.noCsv, e.message));
      return report.build(activities);
    } on FormatException catch (e) {
      final error = e is FileFormatException ? e.error : null;
      report.issues.add(ImportIssue('activities.csv', ImportIssueKind.noCsv, e.message, error));
      return report.build(activities);
    }
    final context = await activities.preparationContext();
    for (final entry in entries) {
      // Doublon d'après le CSV : rien à lire.
      if (await activities.hasDuplicate(entry.sport, entry.date)) {
        report.skipped.add(entry.path);
      } else if (!await File('${root.path}/${entry.path}').exists()) {
        report.issues.add(ImportIssue(entry.path, ImportIssueKind.missingFile));
      } else {
        final result = await _importTask(
          _worker,
          '${root.path}/${entry.path}',
          entry.path.split('/').last,
          context,
          _parse,
          _stats,
          _efforts,
          sport: entry.sport,
          name: entry.name,
        );
        await _finish(report, entry.path, result, defaultName);
      }
      onProgress?.call(report.done, entries.length);
    }
    return report.build(activities);
  }

  Future<void> _finish(
    _ReportBuilder report,
    String file,
    _TaskResult result,
    DefaultName defaultName,
  ) async {
    final prepared = result.prepared;
    if (prepared == null) {
      report.issues.add(ImportIssue(file, result.kind!, result.detail, result.error));
      return;
    }
    final a = prepared.activity;
    if (await activities.hasDuplicate(a.sport, a.start)) {
      report.skipped.add(file);
      return;
    }
    final named = a.name.trim().isEmpty ? prepared.renamed(defaultName(a)) : prepared;
    await activities.commit(named, notify: false);
    report.imported.add(file);
  }
}

/// Plafond d'un fichier importé (64 Mo) : une sortie GPX de 24 h pèse quelques Mo ; au-delà, le
/// fichier est refusé avant d'être lu en mémoire (relecture S4 2.1).
const maxImportBytes = 64 * 1024 * 1024;

/// Résultat d'une tâche d'import : l'activité préparée, ou la raison de l'échec.
class _TaskResult {
  const _TaskResult.ok(PreparedActivity this.prepared) : kind = null, detail = null, error = null;
  const _TaskResult.error(ImportIssueKind this.kind, this.detail, [this.error]) : prepared = null;

  final PreparedActivity? prepared;
  final ImportIssueKind? kind;
  final String? detail;
  final FileError? error;
}

/// Lit, décode et prépare un fichier dans [worker]. Fonction de premier niveau : la fermeture
/// ne capture que des données transmissibles. [sport] et [name] remplacent ceux du fichier ;
/// [bytes], s'il est donné, est le contenu (rien n'est lu sur le disque).
Future<_TaskResult> _importTask(
  Worker worker,
  String path,
  String fileName,
  PreparationContext context,
  ParseFunction parse,
  StatsFunction stats,
  EffortsFunction efforts, {
  String? id,
  Sport? sport,
  String? name,
  String? source,
  double? vo2max,
  Uint8List? bytes,
}) => worker(() {
  try {
    if (bytes == null && File(path).lengthSync() > maxImportBytes) {
      return const _TaskResult.error(ImportIssueKind.tooLarge, null);
    }
    final data = bytes ?? File(path).readAsBytesSync();
    final read = parse(fileName, data, sport: sport);
    // Sortie Garmin, même sans chiffres : version de lecture retenue, pour ne pas la relire.
    final watch = source == ActivitySource.garmin
        ? (read.watch ?? const WatchData()).copyWith(vo2max: vo2max, reader: watchReaderVersion)
        : read.watch;
    final parsed = read.copyWith(id: id, name: name, source: source, watch: watch);
    return _TaskResult.ok(
      prepareActivity(
        parsed,
        autoPause: context.autoPause,
        segments: context.segments,
        stats: stats,
        efforts: efforts,
      ),
    );
  } on FileSystemException catch (e) {
    return _TaskResult.error(ImportIssueKind.unreadable, e.message);
  } on NoTrackException catch (e) {
    return _TaskResult.error(ImportIssueKind.noTrack, e.message, e.error);
  } on FileFormatException catch (e) {
    return _TaskResult.error(ImportIssueKind.invalid, e.message, e.error);
  } on FormatException catch (e) {
    // Lecteur de test ou inattendu : refusé, raison inconnue.
    return _TaskResult.error(ImportIssueKind.invalid, e.message);
  } on Object catch (e) {
    return _TaskResult.error(ImportIssueKind.failed, e.toString());
  }
});

class _ReportBuilder {
  final imported = <String>[];
  final skipped = <String>[];
  final issues = <ImportIssue>[];

  int get done => imported.length + skipped.length + issues.length;

  ImportReport build(ActivityRepository activities) {
    if (imported.isNotEmpty) activities.notifyChanged();
    return ImportReport(imported: imported, skipped: skipped, issues: issues);
  }
}
