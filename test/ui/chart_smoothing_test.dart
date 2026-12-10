// Courbe d'allure moins bruitée (décision S5) : moyenne glissante centrée sur la distance.
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/ui/activities/detail_sections.dart';

void main() {
  test('bruit alterné 2,5 / 3,5 m/s lissé sur 90 m : environ 3 m/s partout', () {
    final profile = [for (var i = 0; i <= 100; i++) (i * 10.0, i.isEven ? 2.5 : 3.5)];
    final smooth = smoothByDistance(profile, 90, 0.5);
    for (final (_, v) in smooth.skip(5).take(90)) {
      expect(v, closeTo(3, 0.06));
    }
  });

  test('arrêt : trou gardé, jamais compté dans la moyenne de ses voisins', () {
    final profile = [(0.0, 3.0), (10.0, 3.0), (20.0, 0.1), (30.0, 3.0), (40.0, 3.0)];
    final smooth = smoothByDistance(profile, 30, 0.5);
    expect(smooth[2].$2, isNull);
    expect([for (final (_, v) in smooth) ?v], everyElement(3.0));
  });

  test('fenêtre nulle (vitesse moyenne inconnue) : courbe inchangée', () {
    final profile = [(0.0, 2.0), (10.0, 4.0), (20.0, 3.0)];
    expect(smoothByDistance(profile, 0, 0.5), [(0.0, 2.0), (10.0, 4.0), (20.0, 3.0)]);
  });
}
