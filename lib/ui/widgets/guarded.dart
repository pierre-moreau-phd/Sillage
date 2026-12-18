import 'dart:async';

import 'package:flutter/material.dart';

import '../error_text.dart';
import '../l10n/app_text.dart';

/// Lance [action] sans l'attendre ; un échec devient le message « Action impossible :
/// raison traduite » au lieu de se perdre (relecture S4 5.6). Textes et messager sont pris
/// tout de suite : l'écran peut s'être fermé entre-temps (supprimer, puis retour à la liste).
void runGuarded(BuildContext context, Future<void> Function() action) {
  unawaited(guarded(AppText.of(context), ScaffoldMessenger.maybeOf(context), action));
}

/// Attend [action] ; son échec s'affiche par [messenger] (voir [runGuarded]).
Future<void> guarded(
  AppText t,
  ScaffoldMessengerState? messenger,
  Future<void> Function() action,
) async {
  try {
    await action();
  } on Object catch (e) {
    debugPrint('Sillage, action en échec : $e'); // journal Android seulement
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.actionFailed(errorText(t, e)))));
  }
}

/// Remplace le message du bas d'écran par [text].
void showMessage(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
