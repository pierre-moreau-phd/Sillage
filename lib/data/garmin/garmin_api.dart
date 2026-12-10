/// Client HTTP de l'API personnelle Garmin (décision 003) : échange de la clé contre un jeton,
/// liste des activités, téléchargement du fichier d'origine.
///
/// Chemins et en-têtes d'après la documentation officielle (Swagger de l'offre Personal) et le
/// dépôt d'exemple `garmin/connect-personal-api-python`. Ni la clé ni le jeton n'apparaissent
/// dans un message d'erreur, un `toString` ou un journal.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'garmin_activity.dart';

/// Adresse de l'API personnelle (serveurs hors Chine).
const garminBaseUrl = 'https://personal.connectapi.garmin.com';

const _tokenPath = '/personalapitoken-service/personal-api/personal-api-key/token';
const _searchPath = '/activitylist-service/activities/search/activities';
const _downloadPath = '/download-service/files/activity/';

/// Raison d'un échec ; le texte affiché vient des ARB.
enum GarminError {
  /// Clé refusée à l'échange (400, 401, 403) : fausse, retirée ou expirée.
  keyRefused,

  /// Jeton refusé par une lecture (401) : le client en redemande un, une fois.
  tokenRefused,

  /// Pas de réseau, serveur injoignable ou délai dépassé.
  network,

  /// Limite de débit (429) ; [GarminException.retryAfter] dit quand réessayer.
  rateLimited,

  /// Activité absente ou interdite au téléchargement (403, 404, 410).
  notFound,

  /// Erreur du serveur (5xx) ou réponse inattendue.
  server,

  /// Erreur de Sillage lui-même pendant la synchro (base, disque, coffre) : rangée comme les
  /// autres échecs au lieu de remonter à l'écran (relecture S4 5.6).
  local,
}

/// Échec d'un appel à l'API Garmin. Ne contient ni la clé, ni le jeton, ni le corps de la réponse.
class GarminException implements Exception {
  /// Crée l'échec.
  const GarminException(this.error, {this.status, this.retryAfter});

  /// Raison.
  final GarminError error;

  /// Code HTTP, s'il y a eu une réponse.
  final int? status;

  /// Délai demandé par l'en-tête `Retry-After` (429), s'il est donné.
  final Duration? retryAfter;

  @override
  String toString() => 'GarminException(${error.name}${status == null ? '' : ', HTTP $status'})';
}

/// Jeton d'accès (JWT) : 24 h, ou moins si la clé expire avant (FAQ Garmin).
class GarminToken {
  GarminToken._(this._value, this.expiresAt, this.issuedAt);

  /// Lit la réponse de l'échange : le JWT en texte brut ; `exp` (et `iat` s'il existe) tirés
  /// de sa charge, sans vérifier la signature. Lève `FormatException` sans citer le contenu.
  factory GarminToken.parse(String body) {
    final value = body.trim();
    final parts = value.split('.');
    if (parts.length != 3) throw const FormatException('Jeton Garmin illisible.');
    try {
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      final exp = (payload as Map<String, Object?>)['exp'] as num;
      final iat = payload['iat'] as num?;
      return GarminToken._(value, _seconds(exp), iat == null ? null : _seconds(iat));
    } on Object {
      throw const FormatException('Jeton Garmin illisible.');
    }
  }

  final String _value;

  /// Fin de validité du jeton.
  final DateTime expiresAt;

  /// Émission du jeton (`iat`), s'il est donné.
  final DateTime? issuedAt;

  /// Valeur de l'en-tête `Authorization`.
  String get authorization => 'Bearer $_value';

  /// Expiration de la clé, quand elle se déduit du jeton : un jeton vit 24 h « ou jusqu'à
  /// l'expiration de la clé, au premier des deux termes » ; s'il vit moins de 23 h, sa fin est
  /// celle de la clé. Null sinon (l'API ne donne pas la date de la clé).
  DateTime? get keyExpiry {
    final issued = issuedAt;
    if (issued == null) return null;
    return expiresAt.difference(issued) < const Duration(hours: 23) ? expiresAt : null;
  }

  @override
  String toString() => 'GarminToken(expire le ${expiresAt.toIso8601String()})';

  static DateTime _seconds(num s) =>
      DateTime.fromMillisecondsSinceEpoch((s * 1000).round(), isUtc: true);
}

/// Appels à l'API personnelle ; [client] injectable (tests).
class GarminApi {
  /// Crée le client ; [now] sert à lire un `Retry-After` donné en date.
  GarminApi({
    http.Client? client,
    this.baseUrl = garminBaseUrl,
    this.timeout = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _client = client ?? http.Client(),
       _now = now ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _now;

  /// Adresse du serveur.
  final String baseUrl;

  /// Délai maximal de chaque appel.
  final Duration timeout;

  /// Échange la clé personnelle [key] contre un jeton (`POST`, en-tête `ApiKey`).
  Future<GarminToken> exchange(String key) async {
    final response = await _send(
      () => _client.post(
        Uri.parse('$baseUrl$_tokenPath'),
        headers: {'Accept': '*/*', 'Authorization': 'ApiKey $key'},
      ),
      refused: const {
        400: GarminError.keyRefused,
        401: GarminError.keyRefused,
        403: GarminError.keyRefused,
      },
    );
    try {
      return GarminToken.parse(response.body);
    } on FormatException {
      throw GarminException(GarminError.server, status: response.statusCode);
    }
  }

  /// Une page de résumés d'activités parties à partir du jour local [from] (inclus), de la
  /// plus ancienne à la plus récente ; [start] : rang de la première (0 au départ).
  Future<List<GarminActivity>> search(
    GarminToken token, {
    required DateTime from,
    required int start,
    required int limit,
  }) async {
    final day =
        '${from.year.toString().padLeft(4, '0')}-${from.month.toString().padLeft(2, '0')}-'
        '${from.day.toString().padLeft(2, '0')}';
    final uri = Uri.parse('$baseUrl$_searchPath').replace(
      queryParameters: {'start': '$start', 'limit': '$limit', 'startDate': day, 'sortOrder': 'asc'},
    );
    final response = await _send(
      () => _client.get(
        uri,
        headers: {'Accept': 'application/json', 'Authorization': token.authorization},
      ),
      refused: const {401: GarminError.tokenRefused, 403: GarminError.keyRefused},
    );
    try {
      return parseGarminActivities(jsonDecode(response.body));
    } on FormatException {
      throw GarminException(GarminError.server, status: response.statusCode);
    }
  }

  /// Fichier d'origine de l'activité [id] : un zip (souvent un seul `.fit`).
  Future<Uint8List> download(GarminToken token, int id) async {
    final response = await _send(
      () => _client.get(
        Uri.parse('$baseUrl$_downloadPath$id'),
        headers: {
          'Accept': 'application/zip, application/x-zip-compressed, application/octet-stream',
          'Authorization': token.authorization,
        },
      ),
      refused: const {
        401: GarminError.tokenRefused,
        403: GarminError.notFound,
        404: GarminError.notFound,
        410: GarminError.notFound,
      },
    );
    if (response.bodyBytes.isEmpty) {
      throw GarminException(GarminError.server, status: response.statusCode);
    }
    return response.bodyBytes;
  }

  /// Ferme le client HTTP.
  void close() => _client.close();

  /// Envoie [request] ; [refused] : raison de chaque code de refus attendu.
  Future<http.Response> _send(
    Future<http.Response> Function() request, {
    required Map<int, GarminError> refused,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      throw const GarminException(GarminError.network);
    } on SocketException {
      throw const GarminException(GarminError.network);
    } on HandshakeException {
      throw const GarminException(GarminError.network);
    } on http.ClientException {
      throw const GarminException(GarminError.network);
    }
    final code = response.statusCode;
    if (code >= 200 && code < 300) return response;
    if (code == 429) {
      throw GarminException(
        GarminError.rateLimited,
        status: code,
        retryAfter: parseRetryAfter(response.headers['retry-after'], _now()),
      );
    }
    throw GarminException(refused[code] ?? GarminError.server, status: code);
  }
}

/// Délai d'un en-tête `Retry-After` : secondes, ou date HTTP ; null s'il est absent ou illisible.
Duration? parseRetryAfter(String? header, DateTime now) {
  final value = header?.trim();
  if (value == null || value.isEmpty) return null;
  final seconds = int.tryParse(value);
  if (seconds != null) return Duration(seconds: seconds < 0 ? 0 : seconds);
  try {
    final wait = HttpDate.parse(value).difference(now);
    return wait.isNegative ? Duration.zero : wait;
  } on FormatException {
    return null;
  } on HttpException {
    return null;
  }
}
