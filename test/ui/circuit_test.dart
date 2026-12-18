import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sillage/domain/domain.dart';
import 'package:sillage/record/permissions.dart';
import 'package:sillage/ui/circuits/circuit_screen.dart';
import 'package:sillage/ui/shell.dart';
import 'package:sillage/ui/tokens.dart';

import '../support/fake_brouter.dart';
import '../support/fake_record.dart';
import '../support/fake_ui.dart';

void main() {
  late FakeBrouter server;
  late UiHarness h;
  setUp(() async {
    server = FakeBrouter();
    h = await UiHarness.open(circuits: server.finder);
    (h.services.permissions as FakePermissions).current = LocationAccess.granted;
  });
  tearDown(() => h.close());

  Future<void> showRecord(WidgetTester tester) async {
    await tester.pumpWidget(h.app(const Shell(initialTab: Shell.record, mapTiles: false)));
    await settle(tester);
  }

  void screen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> openCircuits(WidgetTester tester) async {
    await showRecord(tester);
    (h.services.location as FakeLocation).previewController.add(testPoint(0, 0, accuracy: 5));
    await settle(tester);
    await tester.ensureVisible(find.text('Proposer un circuit')); // petit écran : défile
    await tester.pumpAndSettle();
    await tester.tap(find.text('Proposer un circuit'));
    await settle(tester);
  }

  List<Color?> lines(WidgetTester tester) => [
    for (final layer in tester.widgetList<PolylineLayer>(find.byType(PolylineLayer)))
      for (final line in layer.polylines) line.color,
  ];

  testWidgets('sans position : le bouton attend le GPS', (tester) async {
    await showRecord(tester);
    final button = find.ancestor(
      of: find.text('Proposer un circuit'),
      matching: find.bySubtype<TextButton>(),
    );
    expect(tester.widget<TextButton>(button).onPressed, isNull);
  });

  testWidgets('trouver, choisir, partager et suivre un circuit', (tester) async {
    screen(tester, const Size(412, 915));
    await openCircuits(tester);
    expect(find.textContaining('brouter.de'), findsOneWidget); // dit ce qui part, avant l'envoi
    expect(server.requests, isEmpty);
    await tester.tap(find.text('Vélo chemins'));
    await tester.pumpAndSettle();
    expect(find.text('30 km'), findsOneWidget);
    await tester.tap(find.text('Chercher des circuits'));
    await settle(tester);
    expect(server.requests.first['profile'], 'gravel');
    expect(lines(tester).where((c) => c == SillageColors.circuit), hasLength(1));
    expect(lines(tester), hasLength(3));
    expect(find.text('D+ 12 m · 30 % de chemins'), findsOneWidget);

    await tester.tap(find.byTooltip('Partager le circuit (GPX)'));
    await settle(tester);
    expect(h.files.shared.single.path, endsWith('circuit-gravel-28km.gpx'));
    expect(h.files.shared.single.readAsStringSync(), contains('<type>cycling</type>'));

    await tester.tap(find.text('Suivre ce circuit'));
    await settle(tester);
    expect(find.textContaining('Circuit · 28,3 km'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Vélo')).selected, isTrue);

    await tester.tap(find.text('Départ'));
    await settle(tester);
    (h.services.location as FakeLocation).recordingController.add(testPoint(0, 0));
    await tester.pump();
    await tester.pump();
    expect(lines(tester), contains(SillageColors.circuit));
    await tester.runAsync(h.services.recorder.discard);
    await settle(tester);
    expect(find.text('Proposer un circuit'), findsOneWidget);
  });

  testWidgets('envoi à la montre : le circuit choisi part dans Garmin Connect', (tester) async {
    screen(tester, const Size(412, 915));
    await openCircuits(tester);
    expect(find.text('Envoyer à la montre'), findsNothing); // rien à envoyer avant la recherche
    await tester.tap(find.text('Chercher des circuits'));
    await settle(tester);
    await tester.tap(find.text('Envoyer à la montre'));
    await settle(tester);
    final file = h.files.toGarmin.single;
    expect(file.path, matches(r'/export/circuit-run-\d+km\.gpx$'));
    expect(file.readAsStringSync(), contains('<trkpt'));
    expect(h.files.shared, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(CircuitScreen), findsOneWidget);

    h.files.garminConnect = false;
    await tester.tap(find.text('Envoyer à la montre'));
    await settle(tester);
    expect(find.textContaining("Garmin Connect n'est pas sur ce téléphone"), findsOneWidget);
  });

  testWidgets('circuit retiré par la croix', (tester) async {
    await tester.runAsync(
      () => h.services.followed.follow(
        Circuit(kind: CircuitKind.walk, distance: 4000, points: square(48, 2, 1000)),
      ),
    );
    await showRecord(tester);
    await tester.tap(find.byTooltip('Retirer le circuit'));
    await settle(tester);
    expect(h.services.followed.value, isNull);
    expect(find.text('Proposer un circuit'), findsOneWidget);
  });

  testWidgets('échec : raison en français, nouvel essai possible', (tester) async {
    screen(tester, const Size(412, 915));
    await openCircuits(tester);
    final busy = http.Response('', 403);
    server.script.addAll([busy, busy]);
    await tester.tap(find.text('Chercher des circuits'));
    await settle(tester);
    expect(find.textContaining('le service de calcul est chargé'), findsOneWidget);
    await tester.tap(find.text('Chercher des circuits'));
    await settle(tester);
    expect(find.text('Suivre ce circuit'), findsOneWidget);
    await tester.tap(find.text("D'autres circuits"));
    await settle(tester);
    expect(server.requests.last['roundTripStartDirection'], '320');
  });

  testWidgets('petit écran, grands caractères : rien ne déborde', (tester) async {
    screen(tester, const Size(360, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openCircuits(tester);
    Future<void> toEnd() async {
      final page = find.descendant(
        of: find.byType(CircuitScreen),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(page.first).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }

    await toEnd();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chercher des circuits'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await toEnd();
    expect(find.text('Suivre ce circuit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
