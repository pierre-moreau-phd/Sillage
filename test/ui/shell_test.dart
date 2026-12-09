import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/ui/app.dart';

void main() {
  testWidgets('la coquille montre trois onglets et ouvre les réglages depuis Progrès', (
    tester,
  ) async {
    await tester.pumpWidget(const SillageApp());
    await tester.pumpAndSettle();

    // Trois onglets ; Enregistrer est ouvert au départ.
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.text('Prêt pour une sortie'), findsOneWidget);

    await tester.tap(find.text('Activités'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune activité'), findsOneWidget);

    await tester.tap(find.text('Progrès'));
    await tester.pumpAndSettle();
    expect(find.text("Rien à mesurer pour l'instant"), findsOneWidget);

    await tester.tap(find.byTooltip('Réglages'));
    await tester.pumpAndSettle();
    expect(find.text('Les réglages arrivent bientôt.'), findsOneWidget);
  });

  testWidgets('le thème sombre se construit', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(const SillageApp());
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
