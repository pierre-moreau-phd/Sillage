/// Actions sur une activité : renommer, supprimer (confirmation), exporter en GPX.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../tokens.dart';

/// Partage le tracé de [a] en GPX, ou l'enregistre dans un fichier choisi si [save] ; faux si
/// l'utilisateur annule l'enregistrement (remplaçable dans les tests).
typedef GpxShare = Future<bool> Function(Activity a, {bool save});

/// Nom du fichier exporté : `sillage-2026-11-02-0730.gpx` (départ en heure locale). Le nom de
/// la sortie reste dans le fichier ; le nom du fichier n'a ni espace ni accent.
String gpxFileName(Activity a) {
  final l = a.start.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'sillage-${l.year}-${two(l.month)}-${two(l.day)}-${two(l.hour)}${two(l.minute)}.gpx';
}

/// [GpxShare] par défaut : écrit `toGpx(a)` dans le dossier temporaire de l'application, puis
/// ouvre la feuille de partage d'Android (`share_plus`), ou le « Enregistrer sous » d'Android
/// (`file_picker`) si [save].
///
/// Écriture synchrone : les entrées-sorties asynchrones peuvent attendre derrière des
/// recherches DNS de tuiles bloquées hors réseau (voir `map_tiles.dart`).
Future<bool> shareGpxFile(Activity a, {bool save = false}) async {
  final text = toGpx(a);
  if (save) {
    final bytes = Uint8List.fromList(utf8.encode(text));
    const mime = 'application/gpx+xml';
    return await FilePicker.saveFile(fileName: gpxFileName(a), bytes: bytes, mimeType: mime) !=
        null;
  }
  final dir = Directory('${(await getTemporaryDirectory()).path}/export');
  final file = writeGpxFile(a, dir, text: text);
  // Pas attendu : le partage vers Sillage lui-même ne finit jamais (essai S4, M4).
  unawaited(
    SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/gpx+xml')],
        subject: a.name,
      ),
    ),
  );
  return true;
}

/// Écrit le GPX de [a] dans [dir] (créé au besoin), sous [gpxFileName] ; [text] : `toGpx(a)`
/// déjà calculé. Synchrone (voir [shareGpxFile]).
File writeGpxFile(Activity a, Directory dir, {String? text}) {
  dir.createSync(recursive: true);
  return File('${dir.path}/${gpxFileName(a)}')..writeAsStringSync(text ?? toGpx(a), flush: true);
}

/// Demande un nouveau nom ; null si l'utilisateur annule. Un nom vide n'est pas accepté.
Future<String?> askActivityName(BuildContext context, String current) => showDialog<String>(
  context: context,
  builder: (context) => _RenameDialog(current: current),
);

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.current});

  final String current;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return AlertDialog(
      title: Text(t.activityRenameTitle),
      content: TextField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: t.nameLabel),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelButton)),
        ValueListenableBuilder(
          valueListenable: _name,
          builder: (context, value, _) => TextButton(
            onPressed: value.text.trim().isEmpty ? null : _submit,
            child: Text(t.activityRename),
          ),
        ),
      ],
    );
  }
}

/// Confirmation de suppression ; vrai si l'utilisateur confirme.
Future<bool> confirmActivityDelete(BuildContext context) async {
  final t = AppText.of(context);
  final colors = SillageColors.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t.activityDeleteTitle),
      content: Text(t.activityDeleteBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelButton)),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: colors.alert),
          child: Text(t.activityDelete),
        ),
      ],
    ),
  );
  return ok ?? false;
}
