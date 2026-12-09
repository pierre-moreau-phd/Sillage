import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sillage/data/garmin/garmin_activity.dart';
import 'package:sillage/data/garmin/garmin_api.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_files.dart';
import '../support/fake_garmin.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 9, 8);

  test('jeton : JWT lu sans signature, expiration de la clé déduite d\'un jeton court', () {
    final full = GarminToken.parse(testJwt(t0));
    expect(full.expiresAt, t0.add(const Duration(hours: 24)));
    expect(full.issuedAt, t0);
    expect(full.keyExpiry, isNull);
    final short = GarminToken.parse(' ${testJwt(t0, life: const Duration(hours: 5))}\n');
    expect(short.keyExpiry, t0.add(const Duration(hours: 5)));
    expect(full.toString(), isNot(contains('SIGNATURE')));
    expect(() => GarminToken.parse('pas un jeton'), throwsFormatException);
    expect(() => GarminToken.parse('a.b.c'), throwsFormatException);
  });

  test('Retry-After : secondes, date HTTP, absent ou illisible', () {
    expect(parseRetryAfter('120', t0), const Duration(seconds: 120));
    expect(parseRetryAfter(' 0 ', t0), Duration.zero);
    expect(
      parseRetryAfter(HttpDate.format(t0.add(const Duration(minutes: 3))), t0),
      const Duration(minutes: 3),
    );
    expect(
      parseRetryAfter(HttpDate.format(t0.subtract(const Duration(minutes: 3))), t0),
      Duration.zero,
    );
    expect(parseRetryAfter(null, t0), isNull);
    expect(parseRetryAfter('bientôt', t0), isNull);
  });

  test('liste : tableau ou objet, champs absents tolérés, départ GMT en secours', () {
    final list = parseGarminActivities([
      summary(1, t0, name: ' Tour du lac ', type: 'trail_running', polyline: true),
      {'activityId': 2, 'startTimeGMT': '2026-12-08 17:30:05', 'activityName': ''},
      {'activityName': 'sans identifiant', 'beginTimestamp': 1},
      'n\'importe quoi',
    ]);
    expect(list.map((a) => a.id), [1, 2]);
    expect(list.first.name, 'Tour du lac');
    expect(list.first.sport, Sport.run);
    expect(list.first.hasTrack, isTrue);
    expect(list.last.start, DateTime.utc(2026, 12, 8, 17, 30, 5));
    expect(list.last.name, isNull);
    expect(list.last.sport, isNull);
    expect(parseGarminActivities({'activityList': <Object?>[]}), isEmpty);
    expect(() => parseGarminActivities({'erreur': 1}), throwsFormatException);
  });

  test('sports Garmin → Sillage ; type inconnu → null (le FIT décide)', () {
    const expected = {
      'running': Sport.run,
      'trail_running': Sport.run,
      'treadmill_running': Sport.run,
      'cycling': Sport.ride,
      'road_biking': Sport.ride,
      'mountain_biking': Sport.ride,
      'gravel_cycling': Sport.ride,
      'e_bike_mountain': Sport.ride,
      'virtual_ride': Sport.ride,
      'walking': Sport.walk,
      'casual_walking': Sport.walk,
      'hiking': Sport.hike,
      'mountaineering': Sport.hike,
      'snow_shoe_ws': Sport.hike,
    };
    expected.forEach((key, sport) => expect(garminSport(key), sport, reason: key));
    for (final key in ['kayaking_v2', 'resort_skiing_snowboarding_ws', 'swimming', '', null]) {
      expect(garminSport(key), isNull, reason: key);
    }
  });

  test('téléchargement : FIT tiré du zip, FIT brut accepté, zip sans activité refusé', () {
    final fit = File('$fixtures/course_portion_b.fit').readAsBytesSync();
    final fromZip = garminActivityFile(7, zipOf('course_portion_b.fit'));
    expect(fromZip.name, 'garmin-7.fit');
    expect(fromZip.bytes, fit);
    expect(garminActivityFile(7, fit).name, 'garmin-7.fit');
    expect(
      garminActivityFile(8, zipOf('course_boucle_5km.gpx', name: 'x.GPX')).name,
      'garmin-8.gpx',
    );
    expect(
      () => garminActivityFile(9, zipOf('README.md', name: 'notes.txt')),
      throwsFormatException,
    );
    expect(() => garminActivityFile(9, Uint8List.fromList([1, 2, 3])), throwsFormatException);
  });

  group('appels', () {
    Future<GarminException> failure(
      http.Response response,
      Future<Object?> Function(GarminApi) call,
    ) async {
      final api = GarminApi(client: MockClient((_) async => response), now: () => t0);
      try {
        await call(api);
      } on GarminException catch (e) {
        return e;
      }
      fail('aucune erreur');
    }

    final token = GarminToken.parse(testJwt(t0));
    Future<Object?> search(GarminApi api) => api.search(token, from: t0, start: 0, limit: 20);

    test('échange : POST, en-tête ApiKey, réponse en texte brut', () async {
      late http.Request seen;
      final api = GarminApi(
        client: MockClient((r) async {
          seen = r;
          return http.Response(testJwt(t0), 200);
        }),
      );
      final got = await api.exchange(testKey);
      expect(seen.method, 'POST');
      expect(
        seen.url.toString(),
        'https://personal.connectapi.garmin.com/personalapitoken-service/personal-api/personal-api-key/token',
      );
      expect(seen.headers['Authorization'], 'ApiKey $testKey');
      expect(got.expiresAt, t0.add(const Duration(hours: 24)));
    });

    test('liste : chemin, paramètres et jeton', () async {
      late http.Request seen;
      final api = GarminApi(
        client: MockClient((r) async {
          seen = r;
          return http.Response('[]', 200);
        }),
      );
      await api.search(token, from: DateTime(2026, 11, 9), start: 40, limit: 20);
      expect(seen.url.path, '/activitylist-service/activities/search/activities');
      expect(seen.url.queryParameters, {
        'start': '40',
        'limit': '20',
        'startDate': '2026-11-09',
        'sortOrder': 'asc',
      });
      expect(seen.headers['Authorization'], startsWith('Bearer '));
    });

    test('codes d\'erreur traduits en raisons', () async {
      for (final code in [400, 401, 403]) {
        final e = await failure(http.Response('', code), (api) => api.exchange(testKey));
        expect(e.error, GarminError.keyRefused, reason: '$code');
      }
      expect((await failure(http.Response('', 401), search)).error, GarminError.tokenRefused);
      expect((await failure(http.Response('', 503), search)).error, GarminError.server);
      expect((await failure(http.Response('{}', 200), search)).error, GarminError.server);
      expect(
        (await failure(http.Response('', 404), (api) => api.download(token, 5))).error,
        GarminError.notFound,
      );
      final limited = await failure(http.Response('', 429, headers: {'retry-after': '90'}), search);
      expect(limited.error, GarminError.rateLimited);
      expect(limited.retryAfter, const Duration(seconds: 90));
      expect(
        (await failure(http.Response('pas un jeton', 200), (api) => api.exchange(testKey))).error,
        GarminError.server,
      );
    });

    test('réseau absent ou lent → network', () async {
      for (final error in [
        const SocketException('Failed host lookup'),
        http.ClientException('Connection closed'),
      ]) {
        final api = GarminApi(client: MockClient((_) async => throw error));
        await expectLater(
          api.exchange(testKey),
          throwsA(isA<GarminException>().having((e) => e.error, 'error', GarminError.network)),
        );
      }
      final slow = GarminApi(
        client: MockClient(
          (_) => Future.delayed(const Duration(seconds: 1), () => http.Response('', 200)),
        ),
        timeout: const Duration(milliseconds: 10),
      );
      await expectLater(
        slow.exchange(testKey),
        throwsA(isA<GarminException>().having((e) => e.error, 'error', GarminError.network)),
      );
    });
  });
}
