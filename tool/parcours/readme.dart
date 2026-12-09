// Résultats d'une génération et README de `test/fixtures/`.

import 'scenarios.dart';
import 'trace.dart';

/// Une sortie générée : scénario, échantillons du mouvement, points.
class Generated {
  /// Crée un résultat.
  Generated(this.scenario, this.samples, this.points);

  /// Scénario d'origine.
  final Scenario scenario;

  /// Échantillons (temps, distance le long du tracé).
  final List<Sample> samples;

  /// Points, sans bruit et avec bruit.
  final List<GenPoint> points;

  /// Distance de référence : haversine entre points consécutifs sans bruit, en mètres.
  double get referenceDistance => trackLength([for (final p in points) (p.lat, p.lon)]);

  /// Distance du fichier (points bruités, arrondis), en mètres.
  double get noisyDistance => trackLength([for (final p in points) (p.nLat, p.nLon)]);

  /// Durée totale, en secondes.
  int get duration => samples.last.t;

  /// Durée totale des arrêts, en secondes.
  int get stopSeconds => scenario.stops.fold(0, (sum, s) => sum + s.seconds);

  /// Dénivelé positif sans bruit : (brut, hystérésis 3 m).
  (double, double) get gain => elevationGain([for (final p in points) p.ele]);

  /// Dénivelé positif du fichier, hystérésis 3 m.
  double get noisyGain => elevationGain([for (final p in points) p.nEle]).$2;

  /// Instant (s depuis le départ) où le tracé atteint la distance [d], interpolé.
  double timeAt(double d) {
    for (var i = 1; i < samples.length; i++) {
      final a = samples[i - 1], b = samples[i];
      if (b.s >= d && b.s > a.s) return a.t + (d - a.s) / (b.s - a.s) * (b.t - a.t);
    }
    return samples.last.t.toDouble();
  }
}

String _m(double v) => v.toStringAsFixed(1);

String _clock(num seconds) {
  final s = seconds.round();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, r = s % 60;
  final mm = m.toString().padLeft(2, '0'), ss = r.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
}

/// Texte du README.
String readme(List<Generated> all) {
  final b = StringBuffer()
    ..writeln('# Sorties d\'essai (générées)')
    ..writeln()
    ..writeln(
      'Fichiers produits par `dart run tool/parcours.dart` : ne pas les modifier à la main,',
    )
    ..writeln(
      'relancer l\'outil (déterministe, graine fixe 20261209 : mêmes octets à chaque fois).',
    )
    ..writeln()
    ..writeln('## Méthode')
    ..writeln()
    ..writeln(
      '- Lieu : bois de Vincennes (Paris 12e). Tracés dessinés en mètres dans un plan local',
    )
    ..writeln(
      '  d\'origine 48.8340 N, 2.4400 E, puis convertis en degrés : formes géométriques, pas',
    )
    ..writeln('  les vrais chemins du bois.')
    ..writeln('- Un point par seconde, horodatages UTC entiers. Altitude synthétique (40 à 64 m),')
    ..writeln(
      '  fonction de la seule position : deux passages au même endroit ont la même altitude.',
    )
    ..writeln(
      '- Bruit GPS déterministe : processus AR(1) par axe, écart type 1,5 m, corrélation 0,98',
    )
    ..writeln(
      '  d\'une seconde à l\'autre (dérive lente, comme un vrai récepteur) ; altitude : AR(1)',
    )
    ..writeln('  de 0,8 m. Coordonnées arrondies à 7 décimales, altitude à 0,1 m.')
    ..writeln('- Distances : haversine, rayon 6 371 008,8 m (le même que `lib/domain/geo.dart`).')
    ..writeln(
      '  « Sans bruit » = somme sur les points exacts (non écrits dans le fichier) : c\'est la',
    )
    ..writeln('  **distance de référence**. « Avec bruit » = somme sur les points du fichier.')
    ..writeln('- Pas de précision (`accuracy`) ni de fréquence cardiaque dans ces GPX.')
    ..writeln()
    ..writeln('## Distances de référence')
    ..writeln()
    ..writeln(
      'Nombres avec un point décimal, pour les copier dans les tests. Mouvement théorique =',
    )
    ..writeln('durée − arrêts.')
    ..writeln()
    ..writeln(
      '| Fichier | `type` | Départ (UTC) | Points | Durée | Arrêts | Mouvement '
      '| Tracé (plan, m) | **Sans bruit (m)** | Avec bruit (m) | D+ sans bruit brut / 3 m '
      '| D+ avec bruit 3 m |',
    )
    ..writeln('| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |');
  for (final g in all) {
    final sc = g.scenario;
    final (raw, hyst) = g.gain;
    b.writeln(
      '| `${sc.file}` | ${sc.gpxType} (${sc.sport}) | ${sc.start.toIso8601String()} '
      '| ${g.points.length} | ${_clock(g.duration)} | ${g.stopSeconds} s '
      '| ${_clock(g.duration - g.stopSeconds)} | ${_m(sc.path.length)} '
      '| **${_m(g.referenceDistance)}** | ${_m(g.noisyDistance)} | ${_m(raw)} / ${_m(hyst)} '
      '| ${_m(g.noisyGain)} |',
    );
  }
  b
    ..writeln()
    ..writeln('Le surplus « avec bruit » vient de la dérive GPS (et des arrêts, où le bruit fait')
    ..writeln('bouger le point sur place).')
    ..writeln()
    ..writeln('## Remarques')
    ..writeln();
  for (final g in all) {
    b.writeln('- `${g.scenario.file}` : ${g.scenario.name}. ${g.scenario.note}');
  }
  _portionSection(b, all);
  return b.toString();
}

void _portionSection(StringBuffer b, List<Generated> all) {
  final (lat0, lon0) = frame.toLatLon(portion.points.first);
  final (lat1, lon1) = frame.toLatLon(portion.points.last);
  final arc = trackLength([for (final p in portion.points) frame.toLatLon(p)]);
  b
    ..writeln()
    ..writeln('## Portion commune (segments)')
    ..writeln()
    ..writeln('Les trois courses `course_portion_*.gpx` arrivent chacune par un autre chemin,')
    ..writeln('suivent la même portion d\'ouest en est, puis repartent ailleurs. Arc légèrement')
    ..writeln('courbé (flèche de 60 m).')
    ..writeln()
    ..writeln('- Départ : ${lat0.toStringAsFixed(7)}, ${lon0.toStringAsFixed(7)}')
    ..writeln('- Arrivée : ${lat1.toStringAsFixed(7)}, ${lon1.toStringAsFixed(7)}')
    ..writeln(
      '- Longueur : ${_m(portion.length)} m dans le plan, '
      '${arc.toStringAsFixed(2)} m en haversine',
    )
    ..writeln()
    ..writeln(
      'Allure constante de 50 m avant à 50 m après la portion : le temps théorique est exact.',
    )
    ..writeln()
    ..writeln('| Fichier | Allure | Entrée (s après le départ) | Sortie (s) | **Temps (s)** |')
    ..writeln('| --- | ---: | ---: | ---: | ---: |');
  for (final g in all) {
    final range = g.scenario.portionRange;
    if (range == null) continue;
    final tIn = g.timeAt(range.$1), tOut = g.timeAt(range.$2);
    final id = g.scenario.file.substring('course_portion_'.length, 'course_portion_'.length + 1);
    b.writeln(
      '| `${g.scenario.file}` | ${_clock(portionPaces[id.toUpperCase()]!)}/km '
      '| ${tIn.toStringAsFixed(2)} | ${tOut.toStringAsFixed(2)} '
      '| **${(tOut - tIn).toStringAsFixed(2)}** |',
    );
  }
}
