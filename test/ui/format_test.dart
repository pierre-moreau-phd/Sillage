import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';
import 'package:sillage/ui/format.dart';
import 'package:sillage/ui/l10n/app_text.dart';
import 'package:sillage/ui/sport_text.dart';

void main() {
  test('durées, distances, allures, vitesses, dénivelés en français', () {
    expect(formatDuration(const Duration(seconds: 7)), '0:07');
    expect(formatDuration(const Duration(minutes: 12, seconds: 5)), '12:05');
    expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    expect(formatKm(1234), '1,23');
    expect(formatPace(315), '5:15');
    expect(formatPace(null), unknownValue);
    expect(formatPace(5000), unknownValue);
    expect(formatKmh(10), '36,0');
    expect(formatMeters(12.4), '12');
    expect(formatMeters(null), unknownValue);
  });

  test('nom proposé d’après le sport et l’heure locale', () {
    final t = lookupAppText(const Locale('fr'));
    String name(Sport s, int hour) =>
        t.activityName(s.name, dayMoment(DateTime(2026, 12, 9, hour)));
    expect(name(Sport.run, 7), 'Course du matin');
    expect(name(Sport.ride, 12), 'Vélo du midi');
    expect(name(Sport.walk, 15), "Marche de l'après-midi");
    expect(name(Sport.hike, 19), 'Randonnée du soir');
    expect(name(Sport.run, 23), 'Course de nuit');
    expect(name(Sport.run, 4), 'Course de nuit');
  });

  test('nombres groupés par milliers dans les textes (essai S4, m12)', () {
    final t = lookupAppText(const Locale('fr'));
    final text = t.backupRestored(1000).replaceAll(RegExp(r'[\s\u202f\u00a0]'), ' ');
    expect(text, 'Sauvegarde restaurée : 1 000 activités.');
  });

  test('formatKmh : vitesse inconnue en tiret (relecture S4 4.1)', () {
    expect(formatKmh(null), unknownValue);
    expect(formatKmh(double.nan), unknownValue);
  });
}
