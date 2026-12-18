import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sillage/data/circuits/brouter_api.dart';
import 'package:sillage/data/circuits/followed_circuit.dart';
import 'package:sillage/data/settings_repository.dart';
import 'package:sillage/domain/domain.dart';

import '../support/fake_brouter.dart';
import '../support/fake_record.dart';
import '../support/record_screen_support.dart';

void main() {
  late FakeBrouter server;
  setUp(() => server = FakeBrouter());

  Future<List<Circuit>> find({double meters = 10000, int turn = 0}) => server.finder
      .propose(lat: 48.123456, lon: 2.987654, kind: CircuitKind.run, meters: meters, turn: turn)
      .toList();
  Matcher fails(CircuitError error) =>
      throwsA(isA<CircuitException>().having((e) => e.error, 'error', error));

  test('trois directions ; la distance se règle dès la première réponse', () async {
    server.ratio = 7; // loin du rapport supposé : premier essai 32 % trop long
    final found = await find();
    expect(found, hasLength(3));
    for (final c in found) {
      expect(c.distance, closeTo(10000, 60));
    }
    expect(
      [for (final q in server.requests) q['roundTripStartDirection']],
      ['0', '0', '120', '240'],
    );
    expect(found.first.gain, 12);
    expect(found.first.paths, closeTo(0.3, 1e-9)); // piste sans revêtement + allée en gravier
    expect(found.first.repeated, 0);
  });

  test('position arrondie à 4 décimales ; autres caps à la recherche suivante', () async {
    await find(turn: 2);
    expect(server.requests.first['lonlats'], '2.9877,48.1235');
    expect({for (final q in server.requests) q['roundTripStartDirection']}, {'80', '200', '320'});
  });

  test('aller-retour : un autre cap est essayé', () async {
    server.back = (heading) => heading == 0;
    final found = await find();
    expect(server.requests[1]['roundTripStartDirection'], '25');
    expect(found.first.repeated, 0);
  });

  test('boucle à plus de 25 % de la demande : pas proposée', () async {
    server.script.addAll([
      for (var i = 0; i < 6; i++) http.Response(brouterBody(square(48, 2, 400), 1600), 200),
    ]);
    await expectLater(find(), fails(CircuitError.noRoute));
  });

  test('serveur chargé : un second essai, puis l’échec', () async {
    server.script.add(http.Response('Please, retry later!', 403));
    expect(await find(), hasLength(3));
    final cut = http.Response('operation killed by thread-priority-watchdog after 0 seconds', 400);
    server.script.addAll([cut, cut]);
    await expectLater(find(), fails(CircuitError.busy));
  });

  test('serveur chargé après une première boucle : elle reste', () async {
    final body = brouterBody(square(48, 2, 2500), 10000);
    final busy = http.Response('', 429);
    server.script.addAll([http.Response(body, 200), busy, busy]);
    expect(await find(), hasLength(1));
  });

  test('une direction sans chemin est passée ; aucune : échec', () async {
    final island = http.Response('target island detected for section 0', 400);
    server.script.add(island);
    expect(await find(), hasLength(2));
    server.script.addAll([island, island, island]);
    await expectLater(find(), fails(CircuitError.noRoute));
  });

  test('réponse inattendue, réseau absent', () async {
    server.script.add(http.Response('<html>', 200));
    await expectLater(find(), fails(CircuitError.server));
    server.script.add(http.Response('', 500));
    await expectLater(find(), fails(CircuitError.server));
    final offline = BrouterApi(
      client: MockClient((_) async => throw const SocketException('hors ligne')),
    );
    await expectLater(
      offline.loop(lat: 48, lon: 2, kind: CircuitKind.walk, radius: 1000, heading: 0),
      fails(CircuitError.network),
    );
  });

  group('circuit suivi', () {
    final circuit = Circuit(kind: CircuitKind.run, distance: 4000, points: square(48, 2, 1000));

    test('gardé au relancement, oublié quand la sortie est rangée', () async {
      final dir = Directory.systemTemp.createTempSync('sillage_circuit_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final kv = MemoryKeyValueStore();
      final recorder = newRecorder(FakeLocation(), dir);
      await FollowedCircuit(kv, recorder).follow(circuit);

      final followed = FollowedCircuit(kv, recorder);
      await followed.load();
      expect(followed.value!.points, circuit.points);
      await recorder.start(Sport.run);
      expect(followed.value, isNotNull);
      await recorder.finish();
      expect(followed.value, isNotNull); // écran de fin : la sortie n'est pas encore rangée
      await recorder.discard();
      expect(followed.value, isNull);
      expect(kv.values[FollowedCircuit.key], '');
    });

    test('valeur illisible : aucun circuit', () async {
      final kv = MemoryKeyValueStore()..values[FollowedCircuit.key] = '{"kind":"lune"}';
      final followed = FollowedCircuit(kv, newRecorder(FakeLocation(), Directory.systemTemp));
      await followed.load();
      expect(followed.value, isNull);
    });
  });
}
