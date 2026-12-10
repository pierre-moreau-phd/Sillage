// Règles de sauvegarde Android (décision 004) : rien dans le nuage ; au transfert d'appareil à
// appareil, la base et les tracés seulement ; jamais le coffre ni le journal.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/domain/src/xml_lite.dart';

const _res = 'android/app/src/main/res';

/// Tous les domaines de sauvegarde que Sillage peut remplir.
const _domains = {'root', 'file', 'database', 'sharedpref', 'external'};

/// Fichiers permis au transfert : la base (et ses fichiers SQLite) et les tracés.
const _transfer = {
  'app_flutter/sillage.db',
  'app_flutter/sillage.db-wal',
  'app_flutter/sillage.db-journal',
  'app_flutter/tracks/',
};

XmlNode _read(String path) => parseXml(File('$_res/$path').readAsStringSync());

Set<String> _paths(XmlNode node, String tag) => {
  for (final n in node.all(tag)) '${n.attributes['domain']}:${n.attributes['path']}',
};

void main() {
  test('manifeste : les deux fichiers de règles sont branchés', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
    expect(manifest, isNot(contains('android:allowBackup="false"')));
  });

  test('Android 12+ : nuage vide, transfert de la base et des tracés seulement', () {
    final rules = _read('xml/data_extraction_rules.xml');
    final cloud = rules.child('cloud-backup')!;
    expect(cloud.all('include'), isEmpty);
    expect(_paths(cloud, 'exclude'), {for (final d in _domains) '$d:.'});
    final transfer = rules.child('device-transfer')!;
    // Une liste d'inclusions : rien d'autre ne part (ni coffre, ni journal).
    expect(_paths(transfer, 'include'), {for (final p in _transfer) 'root:$p'});
  });

  test('Android 9 à 11 : inclusions réservées au transfert', () {
    final rules = _read('xml-v28/backup_rules.xml');
    final includes = rules.all('include').toList();
    expect(_paths(rules, 'include'), {for (final p in _transfer) 'root:$p'});
    for (final i in includes) {
      expect(i.attributes['requireFlags'], 'deviceToDeviceTransfer');
    }
  });

  test('Android 7 et 8 : rien du tout (pas de distinction nuage / transfert)', () {
    final rules = _read('xml/backup_rules.xml');
    expect(rules.all('include'), isEmpty);
    expect(_paths(rules, 'exclude'), {for (final d in _domains) '$d:.'});
  });
}
