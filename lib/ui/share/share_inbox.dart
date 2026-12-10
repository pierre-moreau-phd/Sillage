/// Fichiers reçus d'une autre application (partage Android, « Ouvrir avec ») : `MainActivity`
/// copie chaque flux `content://` dans le cache et prévient par le canal `sillage/share`.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Un fichier reçu : copié ([file]) ou refusé avant copie ([error]).
class SharedFile {
  /// Crée l'entrée.
  const SharedFile(this.name, {this.file, this.error});

  /// Nom affiché par l'application d'origine.
  final String name;

  /// Copie dans le cache de Sillage (à supprimer après l'import) ; null si refusé.
  final File? file;

  /// Raison du refus : [SharedError.unsupported] (ni GPX, ni TCX, ni FIT d'après le nom) ou
  /// [SharedError.unreadable] (flux illisible).
  final SharedError? error;
}

/// Pourquoi un fichier reçu n'a pas été copié.
enum SharedError {
  /// Ni `.gpx`, ni `.tcx`, ni `.fit` (compressés ou non).
  unsupported,

  /// Lecture du flux impossible.
  unreadable,

  /// Plus gros que `maxImportBytes` : copie arrêtée (relecture S4 2.1).
  tooLarge,
}

/// Arrivée des fichiers partagés vers Sillage.
abstract interface class ShareInbox {
  /// Chaque lot reçu, application fermée (au lancement) ou ouverte.
  Stream<List<SharedFile>> get received;
}

/// [ShareInbox] du téléphone : canal de méthodes avec `MainActivity` (Kotlin).
class DeviceShareInbox implements ShareInbox {
  /// Crée l'accès ; l'écoute de [received] branche le canal et relève ce qui attend déjà.
  DeviceShareInbox([MethodChannel? channel]) : _channel = channel ?? const MethodChannel(name);

  /// Nom du canal (le même dans `MainActivity.kt`).
  static const name = 'sillage/share';

  final MethodChannel _channel;
  // Vit autant que l'application : jamais fermé.
  late final _controller = StreamController<List<SharedFile>>.broadcast(
    onListen: () {
      // Le gestionnaire d'abord, puis la relève : un lot copié entre les deux est signalé.
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'received') await _take();
      });
      unawaited(_take());
    },
  );

  @override
  Stream<List<SharedFile>> get received => _controller.stream;

  Future<void> _take() async {
    final List<Object?>? raw;
    try {
      raw = await _channel.invokeListMethod<Object?>('take');
    } on MissingPluginException {
      return; // tests, ou plateforme sans partage
    } on PlatformException {
      return;
    }
    final files = [for (final item in raw ?? const <Object?>[]) ?_file(item)];
    if (files.isNotEmpty) _controller.add(files);
  }

  static SharedFile? _file(Object? item) {
    if (item is! Map) return null;
    final name = item['name'], path = item['path'], error = item['error'];
    if (name is! String) return null;
    if (path is String) return SharedFile(name, file: File(path));
    return SharedFile(
      name,
      error: switch (error) {
        'unsupported' => SharedError.unsupported,
        'tooLarge' => SharedError.tooLarge,
        _ => SharedError.unreadable,
      },
    );
  }
}
