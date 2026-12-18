/// État de la synchronisation Garmin, rangé dans la table `settings` : curseur, dernière
/// synchro, dernière erreur, expiration de la clé. Jamais la clé ni le jeton.
library;

import 'dart:convert';

import '../import_report.dart';
import '../settings_repository.dart';
import 'garmin_api.dart';

/// Ce que l'écran montre de la synchronisation.
class GarminStatus {
  /// Crée un état.
  const GarminStatus({
    this.lastSync,
    this.added = 0,
    this.noTrack = 0,
    this.failed = 0,
    this.error,
    this.errorAt,
    this.retryAt,
    this.keyExpiry,
    this.keyExpiryFromApi = false,
    this.historyAt,
    this.historyLeft = 0,
  });

  /// Fin de la dernière synchro réussie.
  final DateTime? lastSync;

  /// Bilan de la dernière synchro réussie : sorties ajoutées, séances sans tracé ignorées,
  /// fichiers refusés.
  final int added, noTrack, failed;

  /// Dernière erreur, si la dernière tentative a échoué.
  final GarminError? error;

  /// Moment de cette erreur.
  final DateTime? errorAt;

  /// Pas de nouvel appel avant cet instant (limite de débit, `Retry-After`).
  final DateTime? retryAt;

  /// Expiration de la clé : déduite du jeton, ou indiquée par Pierre.
  final DateTime? keyExpiry;

  /// Vrai si [keyExpiry] vient de l'API (jeton plus court que 24 h).
  final bool keyExpiryFromApi;

  /// Dernière avancée de l'import de l'historique ; null s'il n'a jamais été lancé.
  final DateTime? historyAt;

  /// Sorties de l'historique encore à importer (import interrompu).
  final int historyLeft;
}

/// Lecture et écriture de l'état dans [kv].
class GarminStatusStore {
  /// Crée l'accès.
  GarminStatusStore(this.kv);

  /// Stockage des réglages.
  final KeyValueStore kv;

  static const _cursor = 'garmin_cursor';
  static const _lastSync = 'garmin_last_sync';
  static const _counts = 'garmin_last_counts';
  static const _error = 'garmin_last_error';
  static const _errorAt = 'garmin_error_at';
  static const _retryAt = 'garmin_retry_at';
  static const _expiry = 'garmin_key_expiry';
  static const _expirySource = 'garmin_key_expiry_source';
  static const _warned = 'garmin_expiry_warned';
  static const _seen = 'garmin_seen';
  static const _historyAt = 'garmin_history_at';
  static const _historyLeft = 'garmin_history_left';

  /// Départ (ms UTC) de la dernière activité Garmin traitée ; null avant la première synchro.
  Future<int?> cursor() async => int.tryParse(await kv.read(_cursor) ?? '');

  /// Avance le curseur.
  Future<void> setCursor(int startMs) => kv.write(_cursor, '$startMs');

  /// Sorties déjà traitées (identifiant Garmin → départ en ms UTC), gardées le temps du
  /// recouvrement de la liste (S5) : une sortie revue n'est pas retéléchargée.
  Future<Map<int, int>> seen() async {
    final text = await kv.read(_seen);
    if (text == null) return {};
    try {
      final map = jsonDecode(text) as Map<String, Object?>;
      return {for (final e in map.entries) int.parse(e.key): (e.value! as num).toInt()};
    } on Object {
      return {};
    }
  }

  /// Range [seen] sans les sorties parties avant [keepFrom] (ms UTC).
  Future<void> setSeen(Map<int, int> seen, int keepFrom) => kv.write(
    _seen,
    jsonEncode({
      for (final e in seen.entries)
        if (e.value >= keepFrom) '${e.key}': e.value,
    }),
  );

  /// État complet.
  Future<GarminStatus> read() async {
    final counts = (await kv.read(_counts) ?? '').split(',').map(int.tryParse).toList();
    int count(int i) => i < counts.length ? counts[i] ?? 0 : 0;
    final error = await kv.read(_error);
    return GarminStatus(
      lastSync: await _date(_lastSync),
      added: count(0),
      noTrack: count(1),
      failed: count(2),
      error: GarminError.values.where((e) => e.name == error).firstOrNull,
      errorAt: await _date(_errorAt),
      retryAt: await _date(_retryAt),
      keyExpiry: await _date(_expiry),
      keyExpiryFromApi: await kv.read(_expirySource) == 'api',
      historyAt: await _date(_historyAt),
      historyLeft: int.tryParse(await kv.read(_historyLeft) ?? '') ?? 0,
    );
  }

  /// Retient une synchro réussie (efface l'erreur).
  Future<void> succeeded(DateTime at, {required int added, int noTrack = 0, int failed = 0}) async {
    await kv.write(_lastSync, '${at.millisecondsSinceEpoch}');
    await kv.write(_counts, '$added,$noTrack,$failed');
    await clearError();
  }

  /// Retient un échec ; [retryAt] : pas d'appel avant (limite de débit).
  Future<void> failed(GarminError error, DateTime at, {DateTime? retryAt}) async {
    await kv.write(_error, error.name);
    await kv.write(_errorAt, '${at.millisecondsSinceEpoch}');
    await kv.write(_retryAt, retryAt == null ? '' : '${retryAt.millisecondsSinceEpoch}');
  }

  /// Retient l'avancée de l'import de l'historique : [left] sorties restent.
  Future<void> setHistory(DateTime at, {required int left}) async {
    await kv.write(_historyAt, '${at.millisecondsSinceEpoch}');
    await kv.write(_historyLeft, '$left');
  }

  /// Efface erreur et délai (nouvelle clé, clé retirée).
  Future<void> clearError() async {
    await kv.write(_error, '');
    await kv.write(_errorAt, '');
    await kv.write(_retryAt, '');
  }

  /// Range l'expiration de la clé ([fromApi] : déduite du jeton) ; null l'efface.
  Future<void> setKeyExpiry(DateTime? at, {required bool fromApi}) async {
    await kv.write(_expiry, at == null ? '' : '${at.millisecondsSinceEpoch}');
    await kv.write(_expirySource, at == null ? '' : (fromApi ? 'api' : 'user'));
  }

  /// Jour (local, `AAAA-MM-JJ`) du dernier avertissement d'expiration.
  Future<String?> warnedOn() async => kv.read(_warned);

  /// Retient le jour de l'avertissement.
  Future<void> setWarnedOn(String day) => kv.write(_warned, day);

  Future<DateTime?> _date(String key) async {
    final ms = int.tryParse(await kv.read(key) ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }
}

/// Issue d'une synchronisation.
enum GarminSyncOutcome {
  /// Aucune clé rangée : rien n'est fait.
  noKey,

  /// Limite de débit en cours (`Retry-After`) : aucun appel avant [GarminStatus.retryAt].
  waiting,

  /// Terminée sans erreur.
  done,

  /// Interrompue par [GarminSyncResult.error] ; le curseur garde ce qui est déjà traité.
  failed,

  /// Pas démarrée : une restauration ou un import est en cours (verrou des données).
  busy,
}

/// Bilan d'une synchronisation.
class GarminSyncResult {
  /// Crée un bilan.
  const GarminSyncResult(
    this.outcome, {
    this.added = 0,
    this.completed = 0,
    this.skipped = 0,
    this.noTrack = 0,
    this.issues = const [],
    this.error,
  });

  /// Issue.
  final GarminSyncOutcome outcome;

  /// Sorties ajoutées ; doublons ignorés (déjà dans Sillage) ; séances sans tracé ignorées.
  final int added, skipped, noTrack;

  /// Sorties déjà rangées, relues pour y ajouter les chiffres de la montre.
  final int completed;

  /// Sorties refusées (fichier illisible, sans position, absent), avec leur raison.
  final List<ImportIssue> issues;

  /// Raison de l'échec ([GarminSyncOutcome.failed]).
  final GarminError? error;
}
