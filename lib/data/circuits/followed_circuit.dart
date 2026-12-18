/// Circuit choisi, affiché sur la carte pendant la sortie.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../domain/domain.dart';
import '../../record/recorder_service.dart';
import '../settings_repository.dart';

/// Circuit suivi, ou null. Gardé sur le téléphone : il revient avec une sortie interrompue.
/// Oublié quand la sortie est rangée ou supprimée (son journal n'existe plus).
class FollowedCircuit extends ValueNotifier<Circuit?> {
  /// Crée le choix, rangé dans [kv] ; suit l'état de [recorder].
  FollowedCircuit(this.kv, this.recorder) : super(null) {
    recorder.addListener(_onRecorder);
  }

  /// Clé du circuit dans les réglages (JSON ; vide : aucun).
  static const key = 'circuit';

  /// Stockage.
  final KeyValueStore kv;

  /// Enregistreur.
  final RecorderService recorder;

  /// Relit le circuit gardé ; illisible : aucun.
  Future<void> load() async {
    final text = await kv.read(key);
    if (value != null || text == null || text.isEmpty) return;
    try {
      value = Circuit.fromJson(jsonDecode(text) as Map<String, Object?>);
    } on Object {
      value = null;
    }
  }

  /// Suit [circuit] (null : plus aucun).
  Future<void> follow(Circuit? circuit) async {
    value = circuit;
    await kv.write(key, circuit == null ? '' : jsonEncode(circuit.toJson()));
  }

  void _onRecorder() {
    if (value == null || recorder.state != RecorderState.idle) return;
    // Écriture manquée : le circuit reviendra au prochain lancement, sans autre effet.
    if (!recorder.journalFile.existsSync()) follow(null).ignore();
  }

  @override
  void dispose() {
    recorder.removeListener(_onRecorder);
    super.dispose();
  }
}
