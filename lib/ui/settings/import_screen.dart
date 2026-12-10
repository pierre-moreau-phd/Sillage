import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/import_report.dart';
import '../../data/strava_zip.dart';
import '../../domain/domain.dart';
import '../error_text.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../share/share_inbox.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'import_report_view.dart';

enum _Phase { idle, extracting, importing }

/// Import : fichiers GPX, TCX ou FIT (plusieurs à la fois, compressés ou non), ou l'archive de
/// compte Strava (`.zip`). Avancement pendant l'import, puis le rapport.
///
/// Ouvert avec [shared] (fichiers partagés depuis une autre application) : les importe tout de
/// suite, montre le rapport, puis supprime les copies.
class ImportScreen extends StatefulWidget {
  /// Crée l'écran.
  const ImportScreen({super.key, this.shared = const []});

  /// Fichiers reçus d'une autre application, à importer dès l'ouverture.
  final List<SharedFile> shared;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  _Phase _phase = _Phase.idle;
  int _done = 0, _total = 0;
  ImportReport? _report;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.shared.isNotEmpty) {
      _phase = _Phase.importing;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_importShared()));
    }
  }

  /// Nom proposé d'une sortie sans nom. Textes pris tout de suite : l'import ou la synchro
  /// continue si l'écran se ferme (relecture S4 1.5 : `AppText.of` levait sur un contexte
  /// détruit et arrêtait le lot sans rien dire).
  String Function(Activity a) _namer() {
    final t = AppText.of(context);
    return (a) => proposedName(t, a.sport, a.start);
  }

  void _onProgress(int done, int total) {
    if (!mounted) return;
    setState(() {
      _done = done;
      _total = total;
    });
  }

  bool _picking = false;

  /// Un seul sélecteur de fichiers à la fois (relecture S4 5.10) ; son erreur devient un
  /// message. Rend null si un sélecteur est déjà ouvert ou en cas d'erreur.
  Future<T?> _pick<T>(AppText t, Future<T> Function() open) async {
    if (_picking) return null;
    _picking = true;
    try {
      return await open();
    } on Object catch (e) {
      _end(error: t.importFailed(errorText(t, e)));
      return null;
    } finally {
      _picking = false;
    }
  }

  void _begin(_Phase phase, int total) => setState(() {
    _phase = phase;
    _done = 0;
    _total = total;
    _report = null;
    _error = null;
  });

  void _end({ImportReport? report, String? error}) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.idle;
      _report = report;
      _error = error;
    });
  }

  Future<void> _importFiles() async {
    final services = SillageScope.of(context);
    final t = AppText.of(context);
    final files = await _pick(t, services.files.pickFiles);
    if (files == null || files.isEmpty || !mounted) return;
    _begin(_Phase.importing, files.length);
    try {
      final report = await services.importer.importFiles(
        files,
        defaultName: _namer(),
        onProgress: _onProgress,
      );
      _end(report: report);
    } on Object catch (e) {
      _end(error: t.importFailed(errorText(t, e)));
    } finally {
      await services.files.cleanUp();
    }
  }

  Future<void> _importShared() async {
    final services = SillageScope.of(context);
    final t = AppText.of(context);
    final copies = [for (final s in widget.shared) ?s.file];
    final refused = [
      for (final s in widget.shared)
        if (s.file == null)
          ImportIssue(s.name, switch (s.error) {
            SharedError.unsupported => ImportIssueKind.unsupported,
            SharedError.tooLarge => ImportIssueKind.tooLarge,
            _ => ImportIssueKind.unreadable,
          }),
    ];
    _begin(_Phase.importing, copies.length);
    try {
      final report = await services.importer.importFiles(
        copies,
        defaultName: _namer(),
        onProgress: _onProgress,
      );
      _end(
        report: ImportReport(
          imported: report.imported,
          skipped: report.skipped,
          issues: [...report.issues, ...refused],
        ),
      );
    } on Object catch (e) {
      _end(error: t.importFailed(errorText(t, e)));
    } finally {
      // Les copies de MainActivity, chacune dans son dossier : le dossier vide part aussi.
      for (final copy in copies) {
        try {
          copy.deleteSync();
          copy.parent.deleteSync();
        } on FileSystemException {
          // déjà partie, ou dossier non vide : rien à faire
        }
      }
    }
  }

  Future<void> _importArchive() async {
    final services = SillageScope.of(context);
    final t = AppText.of(context);
    final zip = await _pick(t, services.files.pickFile);
    if (zip == null || !mounted) return;
    _begin(_Phase.extracting, 0);
    Directory? work;
    try {
      work = await (await services.files.tempDir()).createTemp('archive_');
      final root = await extractStravaZip(zip, work);
      if (mounted) setState(() => _phase = _Phase.importing);
      final report = await services.importer.importStravaArchive(
        root,
        defaultName: _namer(),
        onProgress: _onProgress,
      );
      _end(report: report);
    } on StravaZipException catch (e) {
      _end(
        error: switch (e.error) {
          StravaZipError.notZip => t.importZipNotZip,
          StravaZipError.noCsv => t.importZipNoCsv,
        },
      );
    } on Object catch (e) {
      _end(error: t.importFailed(errorText(t, e)));
    } finally {
      if (work != null && work.existsSync()) work.deleteSync(recursive: true);
      await services.files.cleanUp();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final idle = _phase == _Phase.idle;
    final report = _report, error = _error;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.shared.isEmpty ? t.importTitle : t.shareTitle(widget.shared.length)),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: SillageSizes.gap),
        children: [
          if (!idle)
            Padding(
              padding: const EdgeInsets.all(SillageSizes.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(value: _total > 0 ? _done / _total : null),
                  const SizedBox(height: SillageSizes.gap),
                  Text(
                    _phase == _Phase.extracting
                        ? t.importExtracting
                        : t.importProgress(_done, _total),
                    style: text.bodyMedium?.copyWith(color: colors.muted),
                  ),
                ],
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(SillageSizes.page),
              child: Text(error, style: text.bodyLarge?.copyWith(color: colors.alert)),
            ),
          if (report != null) ...[ImportReportView(report: report), const Divider()],
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
            enabled: idle,
            leading: Icon(Icons.insert_drive_file_outlined, color: colors.primary),
            title: Text(t.importFiles),
            subtitle: Text(t.importFilesBody),
            onTap: () => unawaited(_importFiles()),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: SillageSizes.page),
            enabled: idle,
            leading: Icon(Icons.folder_zip_outlined, color: colors.primary),
            title: Text(t.importArchive),
            subtitle: Text(t.importArchiveBody),
            onTap: () => unawaited(_importArchive()),
          ),
        ],
      ),
    );
  }
}
