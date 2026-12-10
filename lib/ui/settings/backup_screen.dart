import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/backup.dart';
import '../error_text.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../tokens.dart';

/// Sauvegarde : créer un fichier `.sillage` (toutes les données), l'enregistrer dans un fichier
/// choisi ou le partager ; restaurer depuis un fichier choisi, après une confirmation explicite
/// (tout est remplacé).
class BackupScreen extends StatefulWidget {
  /// Crée l'écran.
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;
  String? _message;
  bool _failed = false;

  void _show(String message, {bool failed = false}) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
      _failed = failed;
    });
  }

  /// Crée la sauvegarde puis l'enregistre dans un fichier choisi ([save]) ou la partage.
  ///
  /// Le partage n'est pas attendu : partagé vers Sillage lui-même, son futur ne finit jamais
  /// et l'écran restait bloqué (essai S4, M4). L'état « en cours » est toujours relâché.
  Future<void> _export({required bool save}) async {
    final services = SillageScope.of(context);
    final t = AppText.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final dir = await services.files.tempDir();
      // Les sauvegardes déjà faites ne servent plus : une seule copie dans le cache.
      for (final old in dir.listSync().whereType<File>()) {
        if (old.path.endsWith(backupExtension)) old.deleteSync();
      }
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final file = File(
        '${dir.path}/sillage-${now.year}-${two(now.month)}-${two(now.day)}$backupExtension',
      );
      final info = await services.backup.export(file);
      if (!save) {
        unawaited(
          services.files.share(file).catchError((Object e) {
            _show(t.backupFailed(errorText(t, e)), failed: true);
          }),
        );
        _show(t.backupCreated(info.activities));
      } else if (await services.files.saveAs(file, mimeType: 'application/octet-stream')) {
        _show(t.backupSaved(info.activities));
      } else {
        _show(t.backupSaveCancelled);
      }
    } on Object catch (e) {
      _show(t.backupFailed(errorText(t, e)), failed: true);
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final services = SillageScope.of(context);
    final t = AppText.of(context);
    // Occupé avant d'ouvrir le sélecteur, dans le try : pas de second sélecteur sur un double
    // appui (relecture S4 5.10).
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final file = await services.files.pickFile();
      if (file == null || !mounted) return;
      final info = await services.backup.inspect(file);
      if (!mounted || !await _confirm(info)) {
        _show(t.backupRestoreCancelled);
        return;
      }
      final restored = await services.backup.restore(file);
      _show(t.backupRestored(restored.activities));
    } on BackupException catch (e) {
      _show(t.backupRefused(errorText(t, e)), failed: true);
    } on Object catch (e) {
      _show(t.backupFailed(errorText(t, e)), failed: true);
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
      await services.files.cleanUp();
    }
  }

  Future<bool> _confirm(BackupInfo info) async {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.backupConfirmTitle),
        // Tracés absents du fichier : annoncés avant de tout remplacer (relecture S4 1.8).
        content: Text(
          [
            t.backupConfirmBody(info.created.toLocal(), info.activities),
            if (info.missingTracks > 0) t.backupConfirmMissing(info.missingTracks),
          ].join('\n\n'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelButton)),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: colors.alert),
            child: Text(t.backupConfirmButton),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final message = _message;
    return Scaffold(
      appBar: AppBar(title: Text(t.backupTitle)),
      body: ListView(
        padding: const EdgeInsets.all(SillageSizes.page),
        children: [
          Text(t.backupIntro, style: text.bodyLarge?.copyWith(color: colors.ink)),
          const SizedBox(height: SillageSizes.gap),
          // Rien dans la sauvegarde Android du nuage (décision 004).
          Text(t.backupLocalOnly, style: text.bodyMedium?.copyWith(color: colors.muted)),
          const SizedBox(height: SillageSizes.gapLarge),
          FilledButton.icon(
            onPressed: _busy ? null : () => unawaited(_export(save: true)),
            icon: const Icon(Icons.save_alt),
            label: Text(t.backupSave),
          ),
          const SizedBox(height: SillageSizes.gap),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => unawaited(_export(save: false)),
            icon: const Icon(Icons.ios_share),
            label: Text(t.backupCreate),
          ),
          const SizedBox(height: SillageSizes.gap),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => unawaited(_restore()),
            icon: const Icon(Icons.restore),
            label: Text(t.backupRestore),
          ),
          const SizedBox(height: SillageSizes.gapLarge),
          if (_busy) const LinearProgressIndicator(),
          if (message != null)
            Text(
              message,
              style: text.bodyMedium?.copyWith(color: _failed ? colors.alert : colors.muted),
            ),
        ],
      ),
    );
  }
}
