/// Écran de secours quand les données ne s'ouvrent pas (base abîmée, ou d'une version plus
/// récente de Sillage) : message, rien d'effacé, et « Restaurer une sauvegarde » (relecture S4
/// 5.3). Sans lui, l'application restait sur l'écran de lancement.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../data/backup.dart';
import 'error_text.dart';
import 'l10n/app_text.dart';
import 'settings/file_actions.dart';
import 'tokens.dart';

/// Application réduite à l'écran de secours.
class RescueApp extends StatelessWidget {
  /// Crée l'écran ; [restore] restaure le fichier choisi (base fermée) puis relance Sillage.
  const RescueApp({super.key, required this.error, required this.restore, this.files});

  /// Erreur d'ouverture, dont la raison traduite est montrée.
  final Object error;

  /// Restaure la sauvegarde [file] ; lève `BackupException` si elle est refusée.
  final Future<BackupInfo> Function(File file) restore;

  /// Choix du fichier (remplaçable dans les tests).
  final FileActions? files;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: sillageTheme(Brightness.light),
    darkTheme: sillageTheme(Brightness.dark),
    locale: const Locale('fr'),
    supportedLocales: AppText.supportedLocales,
    localizationsDelegates: AppText.localizationsDelegates,
    debugShowCheckedModeBanner: false,
    home: _RescueScreen(error: error, restore: restore, files: files ?? const DeviceFileActions()),
  );
}

class _RescueScreen extends StatefulWidget {
  const _RescueScreen({required this.error, required this.restore, required this.files});

  final Object error;
  final Future<BackupInfo> Function(File file) restore;
  final FileActions files;

  @override
  State<_RescueScreen> createState() => _RescueScreenState();
}

class _RescueScreenState extends State<_RescueScreen> {
  bool _busy = false;
  String? _message;

  Future<void> _restore() async {
    final t = AppText.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final file = await widget.files.pickFile();
      if (file == null) return;
      await widget.restore(file);
    } on BackupException catch (e) {
      if (mounted) setState(() => _message = t.backupRefused(errorText(t, e)));
    } on Object catch (e) {
      if (mounted) setState(() => _message = t.backupFailed(errorText(t, e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final message = _message;
    return Scaffold(
      appBar: AppBar(title: Text(t.rescueTitle)),
      body: ListView(
        padding: const EdgeInsets.all(SillageSizes.page),
        children: [
          Text(t.rescueBody, style: text.bodyLarge?.copyWith(color: colors.ink)),
          const SizedBox(height: SillageSizes.gapLarge),
          FilledButton.icon(
            onPressed: _busy ? null : () => unawaited(_restore()),
            icon: const Icon(Icons.restore),
            label: Text(t.backupRestore),
          ),
          const SizedBox(height: SillageSizes.gapLarge),
          if (_busy) const LinearProgressIndicator(),
          if (message != null) Text(message, style: text.bodyMedium?.copyWith(color: colors.alert)),
          const SizedBox(height: SillageSizes.gapLarge),
          Text(
            t.rescueDetail(errorText(t, widget.error)),
            style: text.bodySmall?.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}
