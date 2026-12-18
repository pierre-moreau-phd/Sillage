/// Écran Enregistrer, pendant la sortie : chrono, mesures, mini-carte, pause et fin.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../../record/recorder_service.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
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
      body: SafeArea(
        child: ListenableBuilder(
          listenable: recorder,
          builder: (context, _) {
            final s = recorder.snapshot;
            final sport = recorder.sport ?? Sport.run;
            final speed = showsSpeed(sport);
            return Padding(
              padding: const EdgeInsets.all(SillageSizes.page),
              child: Column(
                children: [
                  _Status(recorder: recorder),
                  _Chrono(recorder: recorder),
                  const SizedBox(height: SillageSizes.gap),
                  Row(
                    children: [
                      Expanded(
                        child: Figure(
                          label: t.figureDistance,
                          value: formatKm(s.distance),
                          unit: t.unitKm,
                        ),
                      ),
                      Expanded(
                        child: speed
                            ? Figure(
                                label: t.figureSpeed,
                                // Moins de 2 points : vitesse inconnue, pas « 0,0 ».
                                value: formatKmh(s.pointCount < 2 ? null : s.speed),
                                unit: t.unitKmh,
                              )
                            : Figure(
                                label: t.figurePace,
                                value: formatPace(s.pace),
                                unit: t.unitPace,
                              ),
                      ),
                      Expanded(
                        child: Figure(
                          label: t.figureElevation,
                          value: formatMeters(s.elevationGain),
                          unit: t.unitMeters,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SillageSizes.gapLarge),
                  Expanded(
                    child: LiveMap(points: recorder.points, circuit: circuit, tiles: mapTiles),
                  ),
                  const SizedBox(height: SillageSizes.gapLarge),
                  _Controls(recorder: recorder, onFinish: onFinish),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Indicateur d'état : pause, pause automatique, recherche ou perte du GPS (avec Réessayer).
class _Status extends StatelessWidget {
  const _Status({required this.recorder});

  final RecorderService recorder;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final s = recorder.snapshot;
    final (String? label, IconData icon) = switch (recorder) {
      RecorderService(state: RecorderState.paused) => (t.statusPaused, Icons.pause),
      RecorderService(gpsFailed: true) => (t.statusGpsError, Icons.gps_off),
      _ when s.pointCount == 0 => (t.statusSearching, Icons.gps_not_fixed),
      _ when s.autoPaused => (t.statusAutoPaused, Icons.pause_circle_outline),
      _ => (null, Icons.circle),
    };
    return SizedBox(
      height: SillageSizes.statusHeight,
      child: label == null
          ? null
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Chip(
                  avatar: Icon(icon, size: SillageSizes.chipIcon, color: colors.primary),
                  label: Text(label),
                  backgroundColor: colors.primarySoft,
                  side: BorderSide.none,
                ),
                if (recorder.gpsFailed && recorder.state == RecorderState.recording)
                  TextButton(onPressed: recorder.retryGps, child: Text(t.gpsRetry)),
              ],
            ),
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
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(SillageSizes.radius));
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: SillageSizes.controlHeight,
            child: FilledButton.icon(
              onPressed: paused ? recorder.resume : recorder.pause,
              icon: Icon(paused ? Icons.play_arrow : Icons.pause),
              label: Text(paused ? t.resumeButton : t.pauseButton),
              style: FilledButton.styleFrom(shape: shape),
            ),
          ),
        ),
        const SizedBox(width: SillageSizes.gap),
        Expanded(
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
                    margin: const EdgeInsets.fromLTRB(
                      SillageSizes.page,
                      0,
                      SillageSizes.page,
                      SillageSizes.page + SillageSizes.controlHeight + SillageSizes.gap,
                    ),
                  ),
                ),
              onLongPress: onFinish,
              icon: const Icon(Icons.stop),
              label: Text(t.finishButton),
              style: OutlinedButton.styleFrom(
                shape: shape,
                foregroundColor: colors.ink,
                side: BorderSide(color: colors.ink),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
