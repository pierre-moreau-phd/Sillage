/// Boîtes de dialogue d'un segment : renommer, confirmer la suppression.
library;

import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../tokens.dart';

/// Demande un nouveau nom (prérempli avec [current]) ; null si l'utilisateur annule ou laisse
/// le nom vide ou inchangé.
Future<String?> askSegmentName(BuildContext context, String current) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(current: current),
  );
  final trimmed = name?.trim();
  return trimmed == null || trimmed.isEmpty || trimmed == current ? null : trimmed;
}

/// Boîte « Renommer » ; possède son champ (libéré après l'animation de fermeture).
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.current});

  final String current;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return AlertDialog(
      title: Text(t.segmentsRename),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: t.nameLabel),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelButton)),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(t.segmentsRenameConfirm),
        ),
      ],
    );
  }
}

/// Confirme la suppression d'un segment qui a [efforts] passages ; vrai pour supprimer.
Future<bool> confirmSegmentDelete(BuildContext context, int efforts) async {
  final t = AppText.of(context);
  final colors = SillageColors.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t.segmentsDeleteTitle),
      content: Text(t.segmentsDeleteBody(efforts)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelButton)),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: colors.alert),
          child: Text(t.deleteButton),
        ),
      ],
    ),
  );
  return ok ?? false;
}
