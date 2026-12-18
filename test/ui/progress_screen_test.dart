import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/activities/activity_text.dart';
import 'package:sillage/ui/format.dart';
import 'package:sillage/ui/heat/heat_layer.dart';
import 'package:sillage/ui/heat/heat_screen.dart';
import 'package:sillage/ui/l10n/app_text.dart';
import 'package:sillage/ui/progress/bars_painter.dart';
import 'package:sillage/ui/progress/overview_screen.dart';
import 'package:sillage/ui/progress/records_screen.dart';
import 'package:sillage/ui/progress/trends_screen.dart';
import 'package:sillage/ui/progress/volume_chart.dart';
import 'package:sillage/ui/screens/progress_screen.dart';

import '../support/fake_files.dart';
import '../support/fake_ui.dart';

void main() {
  late UiHarness h;

  setUp(() async => h = await UiHarness.open());
  tearDown(() => h.close());

  Future<void> show(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(h.app(screen));
    await settle(tester);
  }

  /// Une course et un vélo partis maintenant (semaine en cours, quel que soit le jour). À
  /// appeler sans écran abonné aux changements (voir le test des records).
  Future<void> addTwo(WidgetTester tester) => tester.runAsync(() async {
    final now = DateTime.now().toUtc();
    await h.services.activities.save(sampleActivity(start: now, n: 600, name: 'Course test'));
    await h.services.activities.save(
      sampleActivity(sport: Sport.ride, start: now.add(const Duration(hours: 1)), n: 300),
    );
  });

  testWidgets('Progrès vide : explication et accès à l’import', (tester) async {
    await show(tester, const ProgressScreen(mapTiles: false));
    expect(find.text("Rien à mesurer pour l'instant"), findsOneWidget);
    expect(find.text('Importer des sorties'), findsOneWidget);
    expect(find.byType(PeriodVolume), findsNothing);
    await tester.tap(find.text('Importer des sorties'));
    await settle(tester);
    expect(find.text('Fichiers GPX, TCX ou FIT'), findsOneWidget);
  });

  testWidgets('Progrès rempli : semaine en cours, filtre par sport, semaine passée', (
    tester,
  ) async {
    await addTwo(tester);
    final all = (await tester.runAsync(h.services.activities.list))!;
    final total = all.fold(0.0, (s, a) => s + a.distance);
    final run = all.firstWhere((a) => a.sport == Sport.run).distance;

    await show(tester, const ProgressScreen(mapTiles: false));
    expect(find.textContaining('Cette semaine'), findsOneWidget);
    expect(find.textContaining(formatKm(total), findRichText: true), findsOneWidget);
    expect(find.textContaining('2 sorties'), findsOneWidget);

    // Deux sports : filtre « Tous », « Course », « Vélo ».
    await tester.tap(find.widgetWithText(ChoiceChip, 'Course'));
    await tester.pumpAndSettle();
    expect(find.textContaining(formatKm(run), findRichText: true), findsOneWidget);
    expect(find.textContaining('1 sortie'), findsOneWidget);

    // Première barre : il y a 11 semaines, vide.
    final bars = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BarsPainter);
    await tester.tapAt(tester.getTopLeft(bars) + const Offset(4, 70));
    await tester.pumpAndSettle();
    expect(find.textContaining('Semaine du'), findsOneWidget);
    expect(find.textContaining(formatKm(0), findRichText: true), findsOneWidget);
    expect(find.textContaining('aucune sortie'), findsOneWidget);

    // Barres en dénivelé, puis par mois.
    await tester.tap(find.text('D+'));
    await tester.tap(find.text('Mois'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ce mois-ci'), findsOneWidget);
    final chart = tester.widget<CustomPaint>(bars).painter! as BarsPainter;
    expect(chart.values, hasLength(12));
    // Textes du graphique : moyenne des 12 périodes, une date à gauche puis à chaque année ou mois.
    expect(chart.notes!.average(120), 'moyenne 120');
    expect(chart.notes!.ticks.first, isNotNull);

    // Entrées (sous le pli de l'écran d'essai).
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Bilan'), findsOneWidget);
    expect(find.text('Tendances'), findsOneWidget);
    expect(find.text('Records'), findsOneWidget);
    expect(find.text('Segments'), findsOneWidget);
    expect(find.text('Carte de chaleur'), findsOneWidget);
    // Chaque entrée montre son chiffre, pour la course choisie plus haut.
    final year = DateTime.now().year;
    expect(
      find.text('${formatMeters(run / 1000)} km en $year', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('aucun', findRichText: true), findsOneWidget); // segments
    expect(find.textContaining(RegExp(r'^1 mile en \d:\d\d$'), findRichText: true), findsOneWidget);
  });

  testWidgets('Bilan : moyenne par semaine, année, total, plus grandes sorties', (tester) async {
    await addTwo(tester);
    final all = (await tester.runAsync(h.services.activities.list))!;
    final run = all.firstWhere((a) => a.sport == Sport.run);
    await show(tester, const OverviewScreen(mapTiles: false));
    expect(find.text('Par semaine'), findsOneWidget);
    expect(find.text('${DateTime.now().year}'), findsOneWidget);
    // Ouvert sur un sport, pas sur « Tous ».
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Course')).selected, isTrue);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tous'));
    await tester.pumpAndSettle();
    expect(find.text('0,5'), findsWidgets); // 2 sorties en 4 semaines
    expect(find.text("Semaines d'affilée avec une sortie"), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Plus grandes sorties'), findsOneWidget);
    expect(find.text('${formatKm(run.distance)} km'), findsOneWidget);
  });

  testWidgets('Tendances : deux sorties du même sport au moins, puis une courbe par mesure', (
    tester,
  ) async {
    await addTwo(tester);
    await show(tester, const TrendsScreen());
    expect(find.text('Pas encore de tendance'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => h.services.activities.save(
        sampleActivity(start: DateTime.now().toUtc().subtract(const Duration(days: 3)), n: 400),
      ),
    );
    await show(tester, const TrendsScreen());
    expect(find.text('Allure moyenne'), findsOneWidget);
    expect(find.text('Cardio moyen'), findsOneWidget);
    expect(find.text('Mètres par battement'), findsOneWidget);
    // Ni cadence ni montre dans ces sorties : pas de courbe vide.
    expect(find.text('Cadence moyenne'), findsNothing);
    expect(find.text('VO2 max (montre)'), findsNothing);
  });

  testWidgets('Records : vide, puis rempli avec la date et la sortie d’origine', (tester) async {
    await show(tester, const RecordsScreen());
    expect(find.text("Aucun record pour l'instant"), findsOneWidget);

    // Écran démonté pendant l'écriture : ses abonnements tournent dans l'horloge simulée et
    // bloqueraient la base pendant une écriture faite en temps réel.
    await tester.pumpWidget(const SizedBox());
    await addTwo(tester);
    await show(tester, const RecordsScreen());
    // 600 points à environ 2,9 m/s : 400 m, 1 km et 1 mile en course ; le vélo n'a pas 5 km.
    expect(find.text('400 m'), findsOneWidget);
    expect(find.text('1 km'), findsOneWidget);
    expect(find.text('1 mile'), findsOneWidget);
    expect(find.textContaining('Course test'), findsNWidgets(3));
    expect(find.text('Vélo'), findsNothing);
    expect(find.text('Temps écoulé, arrêts compris.'), findsOneWidget); // essai S4, m1
  });

  test('Records : libellés des distances', () {
    final t = lookupAppText(const Locale('fr'));
    // Une seule fonction pour le détail et l'écran Records (relecture S4 6.3).
    expect(recordTargetLabel(t, 400), '400 m');
    expect(recordTargetLabel(t, 5000), '5 km');
    expect(recordTargetLabel(t, 1609), '1 mile');
    expect(recordTargetLabel(t, 21097), 'Semi-marathon');
    expect(recordTargetLabel(t, 42195), 'Marathon');
  });

  testWidgets('Carte de chaleur : vide, puis cases et légende ; filtre par sport', (tester) async {
    await show(tester, const HeatScreen(mapTiles: false));
    expect(find.text('Aucun tracé'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await addTwo(tester);
    await show(tester, const HeatScreen(mapTiles: false));
    final painter = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is HeatPainter);
    expect(painter, findsOneWidget);
    expect(find.textContaining("sorties par case d'environ 10"), findsOneWidget);
    HeatCells cells() => (tester.widget<CustomPaint>(painter).painter! as HeatPainter).cells;
    final both = cells().length;
    // Les deux sorties partent du même point vers l'est : les premières cases comptent 2.
    expect(cells().max, 2);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Vélo'));
    await tester.pumpAndSettle();
    expect(cells().max, 1);
    expect(cells().length, lessThan(both));
    // Relecture S4 4.4, essai S4 m10 : pas de dégradé « 1 → 1 ».
    expect(find.textContaining("1 sortie par case d'environ 10"), findsOneWidget);
    // Légende sous la carte, pas posée dessus (essai S4, M2).
    expect(
      tester.getTopLeft(find.textContaining('1 sortie par case')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byType(FlutterMap)).dy),
    );
  });
}
