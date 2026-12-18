import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/migrations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('schéma 2 → 3 : sorties gardées, cardio moyen repris des statistiques', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('sillage_migration_');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/sillage.db';
    final old = await databaseFactoryFfi.openDatabase(path);
    for (final version in migrations.take(2)) {
      for (final sql in version) {
        await old.execute(sql);
      }
    }
    Future<void> add(String id, String stats) => old.insert('activities', {
      'id': id,
      'sport': 'run',
      'name': id,
      'start': 0,
      'source': 'garmin',
      'pauses': '[]',
      'distance': 5000.0,
      'moving': 1800.0,
      'avg_speed': 2.8,
      'point_count': 2,
      'stats': stats,
    });
    await add('trois', '{"elevationLoss":4.0,"avgHr":145,"maxHr":170}');
    await add('deux', '{"elevationLoss":4.0,"avgHr":98,"maxHr":120}');
    await add('sans', '{"elevationLoss":4.0,"avgHr":null,"maxHr":null}');
    await old.execute('PRAGMA user_version = 2');
    await old.close();

    final db = await openSillageDatabase(databaseFactoryFfi, path);
    addTearDown(db.close);
    final rows = await db.query('activities', columns: ['id', 'avg_hr', 'watch', 'avg_cadence']);
    expect({for (final r in rows) r['id']: r['avg_hr']}, {'trois': 145, 'deux': 98, 'sans': null});
    expect(rows.every((r) => r['watch'] == null && r['avg_cadence'] == null), isTrue);
  });
}
