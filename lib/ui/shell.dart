import 'dart:async';

import 'package:flutter/material.dart';

import '../record/recorder_service.dart';
import 'activities/activities_screen.dart';
import 'app_events.dart';
import 'l10n/app_text.dart';
import 'record/record_screen.dart';
import 'screens/progress_screen.dart';
import 'segments/segment_detail_screen.dart';
import 'services.dart';

/// Coquille : barre du bas à trois onglets (Activités, Enregistrer, Progrès).
///
/// Les onglets gardent leur état quand on passe de l'un à l'autre.
class Shell extends StatefulWidget {
  /// Crée la coquille.
  const Shell({super.key, this.initialTab, this.mapTiles = true});

  /// Rang des onglets.
  static const activities = 0, record = 1, progress = 2;

  /// Onglet ouvert au départ ; null : Activités, ou Enregistrer si une sortie est en cours ou
  /// a été interrompue (à reprendre ou à ranger).
  final int? initialTab;

  /// Charger les tuiles de carte (faux dans les tests).
  final bool mapTiles;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late int _tab = widget.initialTab ?? (_outingWaits ? Shell.record : Shell.activities);

  bool get _outingWaits {
    final recorder = SillageScope.of(context).recorder;
    return recorder.state != RecorderState.idle || recorder.journalFile.existsSync();
  }

  /// Après l'enregistrement d'une sortie : onglet Activités et message.
  void _onSaved(String name) {
    setState(() => _tab = Shell.activities);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(AppText.of(context).savedMessage(name))));
  }

  /// Depuis le détail d'une activité : l'écran du segment touché.
  void _openSegment(String segmentId) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SegmentDetailScreen(segmentId: segmentId, mapTiles: widget.mapTiles),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final services = SillageScope.of(context);
    return AppEvents(
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            ActivitiesScreen(mapTiles: widget.mapTiles, onOpenSegment: _openSegment),
            RecordScreen(
              recorder: services.recorder,
              settings: services.settings,
              permissions: services.permissions,
              location: services.location,
              save: services.activities.save,
              followed: services.followed,
              onSaved: _onSaved,
              active: _tab == Shell.record,
              mapTiles: widget.mapTiles,
            ),
            ProgressScreen(mapTiles: widget.mapTiles),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.route_outlined),
              selectedIcon: const Icon(Icons.route),
              label: t.tabActivities,
            ),
            NavigationDestination(
              icon: const Icon(Icons.radio_button_unchecked),
              selectedIcon: const Icon(Icons.radio_button_checked),
              label: t.tabRecord,
            ),
            NavigationDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights),
              label: t.tabProgress,
            ),
          ],
        ),
      ),
    );
  }
}
