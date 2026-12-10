/// Jeton Garmin gardé en mémoire (jamais sur le disque) et appels qui le renouvellent.
library;

import 'garmin_activity.dart';
import 'garmin_api.dart';
import 'garmin_status.dart';

/// Session : un jeton à la fois, redemandé à l'expiration ou s'il est refusé.
class GarminSession {
  /// Crée la session ; horloge et attente remplaçables dans les tests.
  GarminSession(this.api, this.status, {required this.now, required this.wait});

  /// Appels HTTP.
  final GarminApi api;

  /// État (expiration de la clé déduite du jeton).
  final GarminStatusStore status;

  /// Horloge.
  final DateTime Function() now;

  /// Attente (`Retry-After` court).
  final Future<void> Function(Duration) wait;

  /// `Retry-After` plus court que ceci : on attend puis on réessaie une fois, sans s'arrêter.
  static const shortWait = Duration(seconds: 30);

  GarminToken? _token;

  /// Oublie le jeton (clé changée, retirée ou refusée).
  void forget() => _token = null;

  /// Échange [key] contre un jeton neuf et le garde.
  Future<GarminToken> exchange(String key) async {
    final token = await api.exchange(key);
    _token = token;
    final expiry = token.keyExpiry;
    if (expiry != null) await status.setKeyExpiry(expiry, fromApi: true);
    return token;
  }

  /// Appelle [request] avec un jeton valide : jeton refusé → un nouvel échange puis un essai
  /// (refusé encore : la clé l'est) ; `Retry-After` court → attente puis un essai.
  Future<T> call<T>(String key, Future<T> Function(GarminToken) request) async {
    for (var attempt = 0; ; attempt++) {
      final token = await _tokenFor(key);
      try {
        return await request(token);
      } on GarminException catch (e) {
        final retryAfter = e.retryAfter;
        if (attempt > 0) {
          if (e.error == GarminError.tokenRefused) {
            throw GarminException(GarminError.keyRefused, status: e.status);
          }
          rethrow;
        }
        if (e.error == GarminError.tokenRefused) {
          _token = null;
        } else if (e.error == GarminError.rateLimited &&
            retryAfter != null &&
            retryAfter <= shortWait) {
          await wait(retryAfter);
        } else {
          rethrow;
        }
      }
    }
  }

  /// Toutes les activités parties depuis le jour local [from], de la plus ancienne à la plus
  /// récente, sans doublon d'identifiant ; [maxPages] pages de [pageSize] au plus.
  Future<List<GarminActivity>> listSince(
    String key,
    DateTime from, {
    required int pageSize,
    required int maxPages,
  }) async {
    final byId = <int, GarminActivity>{};
    for (var page = 0; page < maxPages; page++) {
      final items = await call(
        key,
        (t) => api.search(t, from: from, start: page * pageSize, limit: pageSize),
      );
      for (final a in items) {
        byId[a.id] = a;
      }
      if (items.length < pageSize) break;
    }
    return byId.values.toList()..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Jeton en mémoire s'il lui reste plus d'une heure (règle du client officiel), sinon un
  /// nouvel échange.
  Future<GarminToken> _tokenFor(String key) async {
    final cached = _token;
    if (cached != null && cached.expiresAt.difference(now()) > const Duration(hours: 1)) {
      return cached;
    }
    return exchange(key);
  }
}
