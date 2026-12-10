// Échange des fichiers d'une restauration (S5, relecture S4 1.3) : repris ou annulé proprement
// au lancement après un arrêt brutal, jamais effacé à l'aveugle.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/data/restore_swap.dart';

void main() {
  late Directory root;
  late RestoreSwap swap;

  String read(String path) => File('${root.path}/$path').readAsStringSync();
  bool exists(String path) =>
      FileSystemEntity.typeSync('${root.path}/$path') != FileSystemEntityType.notFound;
  void write(String path, String text) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    root = Directory.systemTemp.createTempSync('swap_');
    swap = RestoreSwap(root);
    write('sillage.db', 'ancienne base');
    write('tracks/a.trk', 'ancien tracé');
    write('restore.tmp/sillage.db', 'base restaurée');
    write('restore.tmp/tracks/b.trk', 'tracé restauré');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('échange complet : nouveaux fichiers en place, anciens et marqueur effacés', () {
    swap.swap();
    expect(read('sillage.db'), 'base restaurée');
    expect(read('tracks/b.trk'), 'tracé restauré');
    expect(exists('tracks/a.trk'), isFalse);
    for (final left in ['sillage.db.old', 'tracks.old', 'restore.tmp', 'restore.swap']) {
      expect(exists(left), isFalse, reason: left);
    }
  });

  test('échec pendant l\'échange : tout est remis comme avant', () {
    File('${root.path}/restore.tmp/sillage.db').deleteSync();
    expect(swap.swap, throwsA(isA<FileSystemException>()));
    expect(read('sillage.db'), 'ancienne base');
    expect(read('tracks/a.trk'), 'ancien tracé');
    expect(exists('tracks.old'), isFalse);
    expect(exists('restore.swap'), isFalse);
  });

  test('arrêt brutal au milieu (marqueur « begin ») : annulé au lancement', () {
    // État laissé après les deux premiers renommages : base et tracés mis de côté, nouveaux
    // tracés en place, nouvelle base pas encore.
    File('${root.path}/restore.swap').writeAsStringSync('begin');
    File('${root.path}/sillage.db').renameSync('${root.path}/sillage.db.old');
    Directory('${root.path}/tracks').renameSync('${root.path}/tracks.old');
    Directory('${root.path}/restore.tmp/tracks').renameSync('${root.path}/tracks');
    swap.recover();
    expect(read('sillage.db'), 'ancienne base');
    expect(read('tracks/a.trk'), 'ancien tracé');
    expect(exists('tracks/b.trk'), isFalse);
    expect(exists('restore.swap'), isFalse);
    expect(exists('restore.tmp'), isFalse);
  });

  test('arrêt brutal après la validation (« commit ») : terminé au lancement', () {
    File('${root.path}/restore.swap').writeAsStringSync('commit');
    File('${root.path}/sillage.db').renameSync('${root.path}/sillage.db.old');
    Directory('${root.path}/tracks').renameSync('${root.path}/tracks.old');
    Directory('${root.path}/restore.tmp/tracks').renameSync('${root.path}/tracks');
    File('${root.path}/restore.tmp/sillage.db').renameSync('${root.path}/sillage.db');
    swap.recover();
    expect(read('sillage.db'), 'base restaurée');
    expect(read('tracks/b.trk'), 'tracé restauré');
    expect(exists('tracks.old'), isFalse);
    expect(exists('sillage.db.old'), isFalse);
    expect(exists('restore.swap'), isFalse);
  });

  test('sans marqueur, un ancien tracks.old est mis à part, jamais effacé', () {
    write('tracks.old/c.trk', 'seule copie');
    swap.recover();
    final aside = root.listSync().whereType<Directory>().where(
      (d) => d.path.split('/').last.startsWith('tracks.old-'),
    );
    expect(aside, hasLength(1));
    expect(File('${aside.single.path}/c.trk').readAsStringSync(), 'seule copie');
    expect(read('sillage.db'), 'ancienne base');
  });
}
