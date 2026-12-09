// Générateur TCX (Garmin Training Center) à partir d'une sortie générée.

import 'fit_fixtures.dart' show syntheticHr;
import 'readme.dart';

String _iso(DateTime t) => '${t.toUtc().toIso8601String().split('.').first}Z';

/// Texte TCX de [g] : `Activity Sport="Running"`, un `Lap` par kilomètre (distance théorique),
/// `Trackpoint` avec position, altitude, distance, cardio synthétique et vitesse en extension
/// `ns3:TPX`, un premier `Trackpoint` sans position (montre lancée avant le signal GPS), nom
/// dans `Notes`.
String toTcxText(Generated g, {String sport = 'Running'}) {
  final start = g.scenario.start;
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<TrainingCenterDatabase '
      'xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2" '
      'xmlns:ns3="http://www.garmin.com/xmlschemas/ActivityExtension/v2">',
    )
    ..writeln('  <Activities>')
    ..writeln('    <Activity Sport="$sport">')
    ..writeln('      <Id>${_iso(start)}</Id>');
  var i = 0;
  var lapStart = 0;
  while (i < g.points.length) {
    final lapIndex = (g.samples[i].s / 1000).floor();
    var j = i;
    while (j < g.points.length && (g.samples[j].s / 1000).floor() == lapIndex) {
      j++;
    }
    if (j == i) j = i + 1;
    final first = g.samples[i], last = g.samples[j - 1];
    b
      ..writeln('      <Lap StartTime="${_iso(g.points[i].time)}">')
      ..writeln('        <TotalTimeSeconds>${last.t - first.t}</TotalTimeSeconds>')
      ..writeln('        <DistanceMeters>${(last.s - first.s).toStringAsFixed(1)}</DistanceMeters>')
      ..writeln('        <Intensity>Active</Intensity>')
      ..writeln('        <TriggerMethod>Distance</TriggerMethod>')
      ..writeln('        <Track>');
    if (lapStart == 0) {
      b.writeln(
        '          <Trackpoint><Time>${_iso(start.subtract(const Duration(seconds: 1)))}</Time>'
        '<HeartRateBpm><Value>${syntheticHr(0)}</Value></HeartRateBpm></Trackpoint>',
      );
    }
    for (var k = i; k < j; k++) {
      final p = g.points[k], s = g.samples[k];
      final next = g.samples[k + 1 < g.samples.length ? k + 1 : k];
      final speed = next.t > s.t ? (next.s - s.s) / (next.t - s.t) : 0.0;
      b.writeln(
        '          <Trackpoint><Time>${_iso(p.time)}</Time><Position>'
        '<LatitudeDegrees>${p.nLat.toStringAsFixed(7)}</LatitudeDegrees>'
        '<LongitudeDegrees>${p.nLon.toStringAsFixed(7)}</LongitudeDegrees></Position>'
        '<AltitudeMeters>${p.nEle.toStringAsFixed(1)}</AltitudeMeters>'
        '<DistanceMeters>${s.s.toStringAsFixed(1)}</DistanceMeters>'
        '<HeartRateBpm><Value>${syntheticHr(s.t)}</Value></HeartRateBpm>'
        '<Extensions><ns3:TPX><ns3:Speed>${speed.toStringAsFixed(3)}</ns3:Speed></ns3:TPX>'
        '</Extensions></Trackpoint>',
      );
    }
    b
      ..writeln('        </Track>')
      ..writeln('      </Lap>');
    lapStart++;
    i = j;
  }
  b
    ..writeln('      <Notes>${g.scenario.name}</Notes>')
    ..writeln('    </Activity>')
    ..writeln('  </Activities>')
    ..writeln('</TrainingCenterDatabase>');
  return b.toString();
}
