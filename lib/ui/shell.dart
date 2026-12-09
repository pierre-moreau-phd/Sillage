import 'package:flutter/material.dart';

import 'l10n/app_text.dart';
import 'screens/activities_screen.dart';
import 'screens/progress_screen.dart';
import 'screens/record_screen.dart';

/// Coquille : barre du bas à trois onglets (Enregistrer, Activités, Progrès).
///
/// Les onglets gardent leur état quand on passe de l'un à l'autre.
class Shell extends StatefulWidget {
  /// Crée la coquille ; [initialTab] : 0 Enregistrer, 1 Activités, 2 Progrès.
  const Shell({super.key, this.initialTab = 0});

  /// Onglet ouvert au départ.
  final int initialTab;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [RecordScreen(), ActivitiesScreen(), ProgressScreen()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.radio_button_unchecked),
            selectedIcon: const Icon(Icons.radio_button_checked),
            label: t.tabRecord,
          ),
          NavigationDestination(
            icon: const Icon(Icons.route_outlined),
            selectedIcon: const Icon(Icons.route),
            label: t.tabActivities,
          ),
          NavigationDestination(
            icon: const Icon(Icons.insights_outlined),
            selectedIcon: const Icon(Icons.insights),
            label: t.tabProgress,
          ),
        ],
      ),
    );
  }
}
