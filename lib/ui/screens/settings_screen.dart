import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/garmin/garmin_status.dart';
import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../settings/backup_screen.dart';
import '../settings/garmin_screen.dart';
import '../settings/garmin_text.dart';
import '../settings/import_screen.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/guarded.dart';
import '../widgets/reload_on_changes.dart';

/// Réglages, ouverts depuis Progrès : pause automatique, sport proposé au départ, puis les
/// entrées Garmin (avec la ligne d'état de la synchro), Import et Sauvegarde.
class SettingsScreen extends StatefulWidget {
  /// Crée l'écran.
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with ReloadOnChanges {
  bool? _autoPause;
  Sport _sport = Sport.run;
  bool _garminKey = false;
  GarminStatus _garmin = const GarminStatus();

  // Une restauration remplace aussi les réglages : elle passe par les activités.
  @override
  List<Stream<void>> changesOf(AppServices services) => [
    services.settings.changes,
    services.activities.changes,
    services.garmin.changes,
  ];

  @override
  Future<void> reload() async {
    final services = SillageScope.of(context);
    final settings = services.settings;
    final autoPause = await settings.autoPause();
    final sport = await settings.lastSport();
    final garminKey = await services.garmin.hasKey();
    final garmin = await services.garmin.status.read();
    if (!mounted) return;
    setState(() {
      _autoPause = autoPause;
      _sport = sport ?? Sport.run;
      _garminKey = garminKey;
      _garmin = garmin;
    });
  }

  void _open(Widget screen) =>
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)));

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final services = SillageScope.of(context);
    final settings = services.settings;
    final autoPause = _autoPause;
    const padding = EdgeInsets.symmetric(horizontal: SillageSizes.page);
    return Scaffold(
      appBar: AppBar(title: Text(t.settingsTitle)),
      body: autoPause == null
          ? const SizedBox.shrink()
          : ListView(
              children: [
                SwitchListTile(
                  contentPadding: padding,
                  title: Text(t.settingsAutoPause),
                  subtitle: Text(t.settingsAutoPauseBody),
                  value: autoPause,
                  onChanged: (on) => runGuarded(context, () => settings.setAutoPause(on)),
                ),
                ListTile(
                  contentPadding: padding,
                  title: Text(t.settingsSport),
                  subtitle: Text(t.settingsSportBody),
                  trailing: DropdownButton<Sport>(
                    value: _sport,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final s in Sport.values)
                        DropdownMenuItem(value: s, child: Text(sportLabel(t, s))),
                    ],
                    onChanged: (s) {
                      if (s != null) runGuarded(context, () => settings.setLastSport(s));
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: padding,
                  leading: Icon(Icons.watch_outlined, color: colors.primary),
                  title: Text(t.garminTitle),
                  subtitle: Text(
                    _garminKey
                        ? garminStatusLine(t, _garmin, running: services.garmin.running)
                        : t.garminSettingsOff,
                  ),
                  onTap: () => _open(const GarminScreen()),
                ),
                ListTile(
                  contentPadding: padding,
                  leading: Icon(Icons.file_download_outlined, color: colors.primary),
                  title: Text(t.importTitle),
                  subtitle: Text(t.settingsImportBody),
                  onTap: () => _open(const ImportScreen()),
                ),
                ListTile(
                  contentPadding: padding,
                  leading: Icon(Icons.save_outlined, color: colors.primary),
                  title: Text(t.backupTitle),
                  subtitle: Text(t.settingsBackupBody),
                  onTap: () => _open(const BackupScreen()),
                ),
              ],
            ),
    );
  }
}
