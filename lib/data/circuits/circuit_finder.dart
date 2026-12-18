/// Recherche de circuits : trois boucles de directions différentes, proches de la distance voulue.
library;

import '../../domain/domain.dart';
import 'brouter_api.dart';

/// Propose des boucles en appelant [BrouterApi], un appel à la fois.
class CircuitFinder {
  /// Crée la recherche ; [pause] : attente avant de réessayer un serveur chargé.
  CircuitFinder(this.api, {this.pause = const Duration(seconds: 4)});

  /// Calcul d'itinéraires.
  final BrouterApi api;

  /// Attente avant le second essai d'un serveur chargé.
  final Duration pause;

  /// Propositions par recherche.
  static const proposals = 3;

  /// Écart de distance accepté du premier coup, puis au mieux.
  static const _close = 0.1, _far = 0.25;

  /// Part repassée au-delà de laquelle une autre direction est essayée.
  static const _tooRepeated = 0.3;

  /// Longueur d'une boucle pour un éloignement de 1, en moyenne (mesuré : 4,5 à 6,8 selon le
  /// lieu) ; corrigé ensuite d'après les réponses.
  static const _usualRatio = 5.3;

  /// Boucles d'environ [meters] au départ de ([lat], [lon]), une par une dès qu'elles sont
  /// calculées ; [turn] : rang de la recherche, pour d'autres directions à chaque fois.
  ///
  /// Une boucle à plus de 25 % de la distance voulue n'est pas proposée. Lève
  /// [CircuitException] si aucune ne l'est.
  Stream<Circuit> propose({
    required double lat,
    required double lon,
    required CircuitKind kind,
    required double meters,
    int turn = 0,
  }) async* {
    final found = <Circuit>[];
    var ratio = _usualRatio;

    Future<Circuit> loop(int heading) async {
      final radius = (meters / ratio).round();
      final c = await _patiently(
        () => api.loop(lat: lat, lon: lon, kind: kind, radius: radius, heading: heading % 360),
      );
      ratio = (c.distance / radius).clamp(2, 15).toDouble();
      return c;
    }

    double gap(Circuit c) => (c.distance / meters - 1).abs();
    double flaw(Circuit c) => gap(c) + c.repeated / 2;

    for (var i = 0; i < proposals; i++) {
      final heading = turn * 40 + i * (360 ~/ proposals);
      Circuit? best;
      try {
        best = await loop(heading);
        if (gap(best) > _close || best.repeated > _tooRepeated) {
          // La distance se corrige d'elle-même (`ratio`) ; un aller-retour demande un autre cap.
          final other = await loop(best.repeated > _tooRepeated ? heading + 25 : heading);
          if (flaw(other) < flaw(best)) best = other;
        }
      } on CircuitException catch (e) {
        if (e.error != CircuitError.noRoute && best == null) {
          if (found.isEmpty) rethrow;
          return;
        }
      }
      if (best == null || gap(best) > _far || found.any((c) => _same(c, best!))) continue;
      found.add(best);
      yield best;
    }
    if (found.isEmpty) throw const CircuitException(CircuitError.noRoute);
  }

  /// Un second essai, après [pause], si le serveur est chargé.
  Future<Circuit> _patiently(Future<Circuit> Function() call) async {
    try {
      return await call();
    } on CircuitException catch (e) {
      if (e.error != CircuitError.busy) rethrow;
      await Future<void>.delayed(pause);
      return call();
    }
  }

  static bool _same(Circuit a, Circuit b) =>
      (a.distance - b.distance).abs() < 1 && a.points.length == b.points.length;
}
