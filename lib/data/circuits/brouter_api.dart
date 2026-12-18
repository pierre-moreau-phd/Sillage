/// Client de BRouter (décision 008) : calcul d'une boucle sur les données OpenStreetMap.
///
/// Serveur public `brouter.de`, sans clé ni compte ; il refuse au-delà d'une vingtaine d'appels
/// par minute (403) et coupe les calculs quand il est chargé : peu d'appels, un à la fois.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../domain/domain.dart';

/// Adresse du calcul d'itinéraires.
const brouterUrl = 'https://brouter.de/brouter';

/// Raison d'un échec ; le texte affiché vient des ARB.
enum CircuitError {
  /// Pas de réseau, serveur injoignable ou délai dépassé.
  network,

  /// Trop d'appels, ou serveur chargé : réessayer plus tard.
  busy,

  /// Aucune boucle de cette distance ici (mer, îlot, zone sans chemin).
  noRoute,

  /// Réponse inattendue.
  server,
}

/// Échec du calcul d'un circuit.
class CircuitException implements Exception {
  /// Crée l'échec.
  const CircuitException(this.error);

  /// Raison.
  final CircuitError error;

  @override
  String toString() => 'CircuitException(${error.name})';
}

/// Profil BRouter et réglages de chaque type. `correctMisplacedViaPoints` retire les allers et
/// retours autour des points de passage de la boucle.
Map<String, String> _profile(CircuitKind kind) => {
  'profile:correctMisplacedViaPoints': '1',
  ...switch (kind) {
    CircuitKind.run => const {
      'profile': 'hiking-mountain',
      'profile:iswet': '1', // évite la boue
      'profile:hiking_routes_preference': '0',
    },
    CircuitKind.trail => const {
      'profile': 'hiking-mountain',
      'profile:consider_forest': '1',
      'profile:consider_town': '1',
      'profile:hiking_routes_preference': '0.6',
    },
    CircuitKind.road => const {'profile': 'fastbike', 'profile:consider_traffic': '0.5'},
    CircuitKind.gravel => const {'profile': 'gravel', 'profile:prefer_unpaved_paths': '1'},
    CircuitKind.walk => const {'profile': 'hiking-mountain'},
    CircuitKind.hike => const {
      'profile': 'hiking-mountain',
      'profile:hiking_routes_preference': '0.6',
    },
  },
};

/// Appels à BRouter ; [client] injectable (tests).
class BrouterApi {
  /// Crée le client.
  BrouterApi({http.Client? client, this.timeout = const Duration(seconds: 40)})
    : _client = client ?? http.Client();

  final http.Client _client;

  /// Délai maximal de chaque appel.
  final Duration timeout;

  /// Une boucle de type [kind] au départ de ([lat], [lon]), vers le cap [heading] (degrés) ;
  /// [radius] : éloignement en mètres, dont dépend la longueur.
  ///
  /// La position part arrondie à 4 décimales (une dizaine de mètres) : assez pour la rue.
  Future<Circuit> loop({
    required double lat,
    required double lon,
    required CircuitKind kind,
    required int radius,
    required int heading,
  }) async {
    final uri = Uri.parse(brouterUrl).replace(
      queryParameters: {
        'lonlats': '${lon.toStringAsFixed(4)},${lat.toStringAsFixed(4)}',
        'alternativeidx': '0',
        'format': 'geojson',
        'engineMode': '4', // boucle
        'roundTripDistance': '$radius',
        'roundTripStartDirection': '$heading',
        ..._profile(kind),
      },
    );
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(timeout);
    } on TimeoutException {
      throw const CircuitException(CircuitError.network);
    } on IOException {
      throw const CircuitException(CircuitError.network);
    } on http.ClientException {
      throw const CircuitException(CircuitError.network);
    }
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    switch (response.statusCode) {
      case 200:
        return parseBrouter(body, kind);
      case 403 || 429 || 503:
        throw const CircuitException(CircuitError.busy);
      case 400 when body.contains('watchdog'): // calcul coupé : serveur chargé
        throw const CircuitException(CircuitError.busy);
      case 400:
        throw const CircuitException(CircuitError.noRoute);
      default:
        throw const CircuitException(CircuitError.server);
    }
  }
}

/// Lit la réponse GeoJSON de BRouter ; `CircuitError.server` si elle est inattendue.
Circuit parseBrouter(String body, CircuitKind kind) {
  try {
    final feature = ((jsonDecode(body) as Map)['features'] as List).first as Map;
    final properties = feature['properties'] as Map;
    final line = (feature['geometry'] as Map)['coordinates'] as List;
    final points = <CircuitPoint>[
      for (final c in line.cast<List<Object?>>())
        (
          lat: (c[1]! as num).toDouble(),
          lon: (c[0]! as num).toDouble(),
          ele: c.length > 2 ? (c[2] as num?)?.toDouble() : null,
        ),
    ];
    final distance = double.parse('${properties['track-length']}');
    if (points.length < 2 || distance <= 0) throw const FormatException('boucle vide');
    return Circuit(
      kind: kind,
      distance: distance,
      gain: double.tryParse('${properties['filtered ascend']}'),
      paths: _pathShare(properties['messages']),
      points: points,
    );
  } on Object {
    throw const CircuitException(CircuitError.server);
  }
}

const _paved = {
  'asphalt',
  'paved',
  'concrete',
  'concrete:plates',
  'concrete:lanes',
  'paving_stones',
  'sett',
  'cobblestone',
};

/// Part de la longueur sur chemin, sentier ou sol non revêtu, d'après les étiquettes
/// OpenStreetMap de chaque tronçon (`messages` : une ligne de titres, puis les tronçons).
double? _pathShare(Object? messages) {
  if (messages is! List || messages.length < 2) return null;
  final head = messages.first as List;
  final at = head.indexOf('Distance'), tagsAt = head.indexOf('WayTags');
  if (at < 0 || tagsAt < 0) return null;
  var total = 0.0, paths = 0.0;
  for (final row in messages.skip(1).cast<List<Object?>>()) {
    final length = double.tryParse('${row[at]}') ?? 0;
    final tags = {
      for (final tag in '${row[tagsAt]}'.split(' '))
        if (tag.split('=') case [final key, final value]) key: value,
    };
    final surface = tags['surface'];
    final path = const {'track', 'path', 'bridleway'}.contains(tags['highway']);
    total += length;
    if (surface == null ? path : !_paved.contains(surface)) paths += length;
  }
  return total > 0 ? paths / total : null;
}
