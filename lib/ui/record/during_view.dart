/// Écran Enregistrer, pendant la sortie : carte, puis panneau sombre (chrono, mesures, pause, fin).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../../record/recorder_service.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/map_button.dart';
import '../widgets/map_sheet.dart';
import 'figure.dart';
import 'live_map.dart';

/// Pendant la sortie. Se redessine à chaque événement de [recorder], et le chrono quatre fois
/// par seconde (valeur lue à l'horloge, voir `RecorderService.chrono`).
class DuringView extends StatelessWidget {
  /// Crée la vue.
  const DuringView({
    super.key,
    required this.recorder,
    required this.onFinish,
    this.circuit,
    this.mapTiles = true,
  });

  /// Enregistreur en cours.
  final RecorderService recorder;

  /// Terminer (après l'appui long).
  final VoidCallback onFinish;

  /// Circuit à suivre sur la carte ; null : aucun.
  final Circuit? circuit;

  /// Charger les tuiles de la carte (faux dans les tests).
  final bool mapTiles;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: recorder,
        builder: (context, _) {
          final s = recorder.snapshot;
          final speed = showsSpeed(recorder.sport ?? Sport.run);
          Widget figure(String label, String value, String unit) => Expanded(
            child: Figure(label: label, value: value, unit: unit, tabular: true),
          );
          return MapSheet(
            color: SillageColors.night.background,
            map: LiveMap(points: recorder.points, circuit: circuit, tiles: mapTiles),
            top: Align(
              alignment: Alignment.centerLeft,
              child: _Status(recorder: recorder),
            ),
            // Panneau sombre dans les deux thèmes : lisible dehors, en mouvement.
            sheet: Theme(
              data: _night,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    SillageSizes.page,
                    SillageSizes.page,
                    SillageSizes.page,
                    0,
                  ),
                  child: Column(
                    children: [
                      _Chrono(recorder: recorder),
                      const SizedBox(height: SillageSizes.page),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: SillageSizes.gap * 1.5,
                        children: [
                          figure(t.figureDistance, formatKm(s.distance), t.unitKm),
                          if (speed)
                            // Moins de 2 points : vitesse inconnue, pas « 0,0 ».
                            figure(
                              t.figureSpeed,
                              formatKmh(s.pointCount < 2 ? null : s.speed),
                              t.unitKmh,
                            )
                          else
                            figure(t.figurePace, formatPace(s.pace), t.unitPace),
                          figure(t.figureElevation, formatMeters(s.elevationGain), t.unitMeters),
                        ],
                      ),
                      const SizedBox(height: SillageSizes.gapLarge),
                      _Controls(recorder: recorder, onFinish: onFinish),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static final ThemeData _night = sillageTheme(Brightness.dark, palette: SillageColors.night);
}

/// Pastille d'état : pause, pause automatique, recherche ou perte du GPS (avec Réessayer) ; rien
/// quand tout va bien.
class _Status extends StatelessWidget {
  const _Status({required this.recorder});

  final RecorderService recorder;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final s = recorder.snapshot;
    final (String label, IconData icon)? status = switch (recorder) {
      RecorderService(state: RecorderState.paused) => (t.statusPaused, Icons.pause),
      RecorderService(gpsFailed: true) => (t.statusGpsError, Icons.gps_off),
      _ when s.pointCount == 0 => (t.statusSearching, Icons.gps_not_fixed),
      _ when s.autoPaused => (t.statusAutoPaused, Icons.pause_circle_outline),
      _ => null,
    };
    if (status == null) return const SizedBox.shrink();
    return MapPill(
      icon: status.$2,
      label: status.$1,
      action: recorder.gpsFailed && recorder.state == RecorderState.recording
          ? TextButton(onPressed: recorder.retryGps, child: Text(t.gpsRetry))
          : null,
    );
  }
}

/// Chrono, rafraîchi par une minuterie (la valeur vient de l'horloge, pas du nombre d'images).
class _Chrono extends StatefulWidget {
  const _Chrono({required this.recorder});

  final RecorderService recorder;

  @override
  State<_Chrono> createState() => _ChronoState();
}

class _ChronoState extends State<_Chrono> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        formatDuration(widget.recorder.chrono()),
        style: figureStyle.copyWith(fontSize: SillageSizes.chrono, color: colors.ink),
      ),
    );
  }
}

/// Pause / Reprendre et Terminer (appui long : pas de fin par erreur).
class _Controls extends StatelessWidget {
  const _Controls({required this.recorder, required this.onFinish});

  final RecorderService recorder;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final paused = recorder.state == RecorderState.paused;
    final text = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600);
    const padding = EdgeInsets.symmetric(horizontal: SillageSizes.gap);
    Widget label(String text) => FittedBox(fit: BoxFit.scaleDown, child: Text(text));
    return Row(
      spacing: SillageSizes.gap * 1.5,
      children: [
        Expanded(
          flex: 3,
          child: SizedBox(
            height: SillageSizes.controlHeight,
            child: FilledButton.icon(
              onPressed: paused ? recorder.resume : recorder.pause,
              icon: Icon(paused ? Icons.play_arrow : Icons.pause, size: SillageSizes.sportIcon),
              label: label(paused ? t.resumeButton : t.pauseButton),
              style: FilledButton.styleFrom(textStyle: text, padding: padding),
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: SizedBox(
            height: SillageSizes.controlHeight,
            child: OutlinedButton.icon(
              // Bandeau flottant au-dessus des boutons, pas dessus (essai S4, m3).
              onPressed: () => ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(t.finishHint),
                    behavior: SnackBarBehavior.floating,
                    margin: EdgeInsets.fromLTRB(
                      SillageSizes.page,
                      0,
                      SillageSizes.page,
                      MediaQuery.viewPaddingOf(context).bottom +
                          MapSheet.overlap +
                          SillageSizes.controlHeight +
                          SillageSizes.gap,
                    ),
                  ),
                ),
              onLongPress: onFinish,
              icon: const Icon(Icons.stop),
              label: label(t.finishButton),
              style: OutlinedButton.styleFrom(
                textStyle: text,
                padding: padding,
                foregroundColor: colors.ink,
                side: BorderSide(color: colors.line, width: SillageSizes.chartLine),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
