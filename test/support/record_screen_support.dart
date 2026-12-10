// Aides des tests de l'écran Enregistrer (record_screen_test, record_screen_unknown_test).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillage/record/recorder_service.dart';

import 'fake_domain.dart';
import 'fake_record.dart';

/// Quelques images, sans attendre la fin des minuteries périodiques (chrono).
Future<void> pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Enregistreur sur le GPS factice, journal dans [dir], pause automatique active.
RecorderService newRecorder(FakeLocation location, Directory dir) => RecorderService(
  location: location,
  journalFile: File('${dir.path}/recording.journal'),
  autoPause: () async => true,
  tracker: fakeTracker,
);
