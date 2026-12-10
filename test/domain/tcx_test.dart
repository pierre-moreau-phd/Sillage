import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/domain.dart';

import 'helpers.dart';

String _tcx(String sport, String trackpoints, {String notes = ''}) =>
    '<?xml version="1.0"?><TrainingCenterDatabase '
    'xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2"><Activities>'
    '<Activity Sport="$sport"><Id>2026-01-01T00:00:00Z</Id><Lap StartTime="2026-01-01T00:00:00Z">'
    '<Track>$trackpoints</Track></Lap>$notes</Activity></Activities></TrainingCenterDatabase>';

String _tp(int s, double east) =>
    '<Trackpoint><Time>2026-01-01T00:00:${s.toString().padLeft(2, '0')}Z</Time><Position>'
    '<LatitudeDegrees>$lat0</LatitudeDegrees>'
    '<LongitudeDegrees>${lon0 + eastDegrees(east)}</LongitudeDegrees></Position></Trackpoint>';

void main() {
  test('fixture : mêmes points que le GPX, nom, sport, cardio, tours', () {
    final tcx = parseTcx(fixtureText('course_boucle_5km.tcx'));
    final gpx = gpxFixture('course_boucle_5km.gpx');
    expect(tcx.name, 'Boucle du bois');
    expect(tcx.sport, Sport.run);
    expect(tcx.source, ActivitySource.tcx);
    expect(tcx.points.map((p) => (p.time, p.lat, p.lon, p.ele)), [
      for (final p in gpx.points) (p.time, p.lat, p.lon, p.ele),
    ]);
    expect(tcx.points.every((p) => p.hr != null), isTrue);
    final stats = computeStats(tcx);
    expect(stats.distance, closeTo(5025.0, 0.06));
    expect(stats.avgHr, inInclusiveRange(130, 155));
  });

  test('sports : Running, Biking, Other ; sport imposé', () {
    final points = [for (var s = 0; s <= 10; s++) _tp(s, s * 10.0)].join();
    expect(parseTcx(_tcx('Biking', points)).sport, Sport.ride);
    expect(parseTcx(_tcx('Running', points)).sport, Sport.run);
    // 10 m/s, « Other » (S5) : sport autre, plafond large, aucun point retiré.
    final other = parseTcx(_tcx('Other', points));
    expect(other.sport, Sport.other);
    expect(other.points, hasLength(11));
    final forced = parseTcx(_tcx('Other', points), sport: Sport.ride);
    expect(forced.sport, Sport.ride);
    expect(forced.points, hasLength(11));
  });

  test('Notes = nom ; Trackpoint sans position ignoré', () {
    final a = parseTcx(
      _tcx(
        'Running',
        '<Trackpoint><Time>2026-01-01T00:00:00Z</Time></Trackpoint>${_tp(1, 0)}${_tp(2, 3)}',
        notes: '<Notes>Séance de côtes</Notes>',
      ),
    );
    expect(a.name, 'Séance de côtes');
    expect(a.points, hasLength(2));
    expect(a.start, DateTime.utc(2026, 1, 1, 0, 0, 1));
  });

  test('erreurs claires', () {
    Matcher refused(FileError error) =>
        throwsA(isA<FileFormatException>().having((e) => e.error, 'error', error));
    expect(() => parseTcx('<gpx></gpx>'), refused(FileError.wrongFormat));
    expect(
      () => parseTcx('<TrainingCenterDatabase><Activities/></TrainingCenterDatabase>'),
      refused(FileError.noPoints),
    );
    expect(
      () => parseTcx(_tcx('Running', '<Trackpoint><Time>2026-01-01T00:00:00Z</Time></Trackpoint>')),
      refused(FileError.noPoints),
    );
  });
}
