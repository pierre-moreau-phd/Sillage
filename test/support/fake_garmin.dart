// Faux serveur de l'API personnelle Garmin (lot S3c) : jetons, liste paginée, téléchargements
// en zip, erreurs scriptées ; chaque requête est gardée pour les vérifications.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_files.dart';

/// Clé d'essai, reconnaissable si elle fuit quelque part.
const testKey = 'CLE-SECRETE-0123456789-abcdefghij';

/// JWT d'essai (signature factice) émis à [issued], valable [life].
String testJwt(DateTime issued, {Duration life = const Duration(hours: 24), String tag = 'a'}) {
  String part(Object json) => base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final iat = issued.millisecondsSinceEpoch ~/ 1000;
  return '${part({'alg': 'RS256'})}.${part({'iat': iat, 'exp': iat + life.inSeconds, 'sub': tag})}'
      '.SIGNATURE-$tag';
}

/// Zip contenant le fichier d'essai [fixture] (comme le téléchargement Garmin).
Uint8List zipOf(String fixture, {String name = '123_ACTIVITY.fit'}) {
  final bytes = File('$fixtures/$fixture').readAsBytesSync();
  final archive = Archive()..add(ArchiveFile.bytes(name, bytes));
  return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
}

/// Résumé d'activité au format de la liste Garmin.
Map<String, Object?> summary(
  int id,
  DateTime start, {
  String? name,
  String? type,
  bool? polyline,
}) => {
  'activityId': id,
  'activityName': ?name,
  'beginTimestamp': start.millisecondsSinceEpoch,
  'startTimeGMT': start.toUtc().toIso8601String().substring(0, 19).replaceFirst('T', ' '),
  if (type != null) 'activityType': {'typeId': 1, 'typeKey': type, 'parentTypeId': 17},
  'hasPolyline': ?polyline,
};

/// Faux serveur : [activities] servies triées par départ, [files] par identifiant ; une file
/// [script] de réponses forcées passe avant le comportement normal.
class FakeGarmin {
  /// Crée le serveur ; [now] date les jetons émis.
  FakeGarmin({required this.now});

  /// Horloge du serveur.
  DateTime Function() now;

  /// Activités de la liste.
  final List<Map<String, Object?>> activities = [];

  /// Téléchargements par identifiant d'activité.
  final Map<int, Uint8List> files = {};

  /// Réponses forcées, prises dans l'ordre (chemin attendu → réponse).
  final List<(String, http.Response Function())> script = [];

  /// Requêtes reçues.
  final List<http.Request> requests = [];

  /// Durée de vie des jetons émis.
  Duration tokenLife = const Duration(hours: 24);

  /// Jetons émis.
  final List<String> tokens = [];

  /// Client HTTP à donner à `GarminApi`.
  late final http.Client client = MockClient((request) async {
    requests.add(request);
    final path = request.url.path;
    if (script.isNotEmpty && path.contains(script.first.$1)) return script.removeAt(0).$2();
    if (path.endsWith('/personal-api-key/token')) {
      if (request.headers['Authorization'] != 'ApiKey $testKey') return http.Response('', 401);
      final token = testJwt(now(), life: tokenLife, tag: '${tokens.length}');
      tokens.add(token);
      return http.Response(token, 200);
    }
    if (!(request.headers['Authorization'] ?? '').startsWith('Bearer ${tokens.lastOrNull}')) {
      return http.Response('', 401);
    }
    if (path.endsWith('/activities/search/activities')) {
      final q = request.url.queryParameters;
      final start = int.parse(q['start']!), limit = int.parse(q['limit']!);
      final sorted = [...activities]
        ..sort((a, b) => (a['beginTimestamp']! as int).compareTo(b['beginTimestamp']! as int));
      final page = sorted.skip(start).take(limit).toList();
      return http.Response(jsonEncode(page), 200);
    }
    final id = int.tryParse(path.split('/').last);
    final file = files[id];
    if (path.contains('/download-service/files/activity/') && file != null) {
      return http.Response.bytes(file, 200);
    }
    return http.Response('', 404);
  });

  /// Requêtes reçues sur un chemin qui contient [part].
  List<http.Request> on(String part) => [
    for (final r in requests)
      if (r.url.path.contains(part)) r,
  ];
}
