/// Écran Enregistrer, avant le départ : carte de ta position, état du GPS, sport, bouton Départ.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../../record/permissions.dart';
import '../l10n/app_text.dart';
import '../tokens.dart';
import '../widgets/map_button.dart';
import '../widgets/map_sheet.dart';
import '../widgets/settings_button.dart';
import 'live_map.dart';
import 'sport_picker.dart';

/// Avant le départ.
class BeforeView extends StatelessWidget {
  /// Crée la vue.
  const BeforeView({
    super.key,
    required this.sport,
    required this.access,
    required this.fix,
    required this.busy,
    required this.onSport,
    required this.onStart,
    required this.onAllow,
    required this.onAppSettings,
    required this.onLocationSettings,
    this.circuit,
    this.followed,
    this.mapTiles = true,
  });

  /// Sport choisi.
  final Sport sport;

  /// Accès à la position ; null tant qu'on ne le connaît pas.
  final LocationAccess? access;

  /// Dernière position de l'aperçu GPS ; null pendant la recherche.
  final TrackPoint? fix;

  /// Vrai pendant le démarrage (boutons inactifs).
  final bool busy;

  /// Choix d'un sport.
  final ValueChanged<Sport> onSport;

  /// Départ.
  final VoidCallback onStart;

  /// Demande de l'autorisation de position.
  final VoidCallback onAllow;

  /// Ouverture des réglages de Sillage.
  final VoidCallback onAppSettings;

  /// Ouverture des réglages de localisation.
  final VoidCallback onLocationSettings;

  /// Place du circuit, en bas de la carte (position autorisée seulement).
  final Widget? circuit;

  /// Circuit suivi, dessiné sur la carte ; null : aucun.
  final Circuit? followed;

  /// Charger les tuiles de carte (faux dans les tests).
  final bool mapTiles;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final granted = access == LocationAccess.granted;
    return Scaffold(
      body: MapSheet(
        map: granted
            ? LiveMap(points: const [], fix: fix, circuit: followed, tiles: mapTiles)
            : _Blocked(
                access: access,
                onAppSettings: onAppSettings,
                onLocationSettings: onLocationSettings,
              ),
        top: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _GpsStatus(access: access, fix: fix, onAllow: onAllow),
              ),
            ),
            const SizedBox(width: SillageSizes.gap),
            const MapDisc(child: SettingsButton()),
          ],
        ),
        bottom: granted ? circuit : null,
        sheet: Padding(
          padding: const EdgeInsets.fromLTRB(
            SillageSizes.gap * 1.5,
            SillageSizes.page * 1.25,
            SillageSizes.gap * 1.5,
            0,
          ),
          child: Column(
            children: [
              SportPicker(selected: sport, onChanged: busy ? null : onSport),
              const SizedBox(height: SillageSizes.page * 1.25),
              SizedBox.square(
                dimension: SillageSizes.startButton,
                child: FilledButton(
                  onPressed: busy || !_canStart ? null : onStart,
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                    textStyle: displayStyle(SillageSizes.sportIcon, colors.onPrimary),
                  ),
                  child: busy
                      ? CircularProgressIndicator(color: colors.onPrimary)
                      : FittedBox(fit: BoxFit.scaleDown, child: Text(t.recordStart)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Départ possible sauf si seuls les réglages peuvent débloquer la position. En position
  /// approximative, Départ redemande : Android propose alors de passer en position exacte.
  bool get _canStart =>
      access != LocationAccess.deniedForever && access != LocationAccess.serviceDisabled;
}

/// Pastille d'état du GPS ; rien quand un message prend la place de la carte.
class _GpsStatus extends StatelessWidget {
  const _GpsStatus({required this.access, required this.fix, required this.onAllow});

  final LocationAccess? access;
  final TrackPoint? fix;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    switch (access) {
      case LocationAccess.denied:
        return MapPill(
          icon: Icons.location_off_outlined,
          label: t.gpsNotAllowed,
          active: false,
          action: TextButton(onPressed: onAllow, child: Text(t.gpsAllow)),
        );
      case LocationAccess.granted:
        final accuracy = fix?.accuracy;
        final weak = accuracy != null && accuracy > maxAccuracy;
        return MapPill(
          icon: accuracy == null ? Icons.gps_not_fixed : Icons.gps_fixed,
          label: accuracy == null
              ? t.gpsSearching
              : weak
              ? t.gpsWeak(accuracy.round())
              : t.gpsReady(accuracy.round()),
          active: accuracy != null && !weak,
        );
      case null ||
          LocationAccess.deniedForever ||
          LocationAccess.approximate ||
          LocationAccess.serviceDisabled:
        return const SizedBox.shrink();
    }
  }
}

/// À la place de la carte quand la position manque : ce qu'il faut régler, et le bouton.
class _Blocked extends StatelessWidget {
  const _Blocked({
    required this.access,
    required this.onAppSettings,
    required this.onLocationSettings,
  });

  final LocationAccess? access;
  final VoidCallback onAppSettings, onLocationSettings;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final (String? body, String action, VoidCallback onAction) = switch (access) {
      LocationAccess.approximate => (t.locationApproximateBody, t.openAppSettings, onAppSettings),
      LocationAccess.deniedForever => (t.locationDeniedBody, t.openAppSettings, onAppSettings),
      LocationAccess.serviceDisabled => (
        t.locationServiceOffBody,
        t.openLocationSettings,
        onLocationSettings,
      ),
      _ => (null, '', onAppSettings),
    };
    return ColoredBox(
      color: colors.background,
      child: body == null
          ? null
          : Padding(
              padding: EdgeInsets.fromLTRB(
                SillageSizes.page,
                MediaQuery.paddingOf(context).top + SillageSizes.mapButton,
                SillageSizes.page,
                MapSheet.overlap,
              ),
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_off_outlined,
                        color: colors.alert,
                        size: SillageSizes.emptyIcon,
                      ),
                      const SizedBox(height: SillageSizes.gap),
                      Text(
                        t.locationDeniedTitle,
                        textAlign: TextAlign.center,
                        style: text.titleMedium?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: SillageSizes.gap),
                      Text(
                        body,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(color: colors.muted),
                      ),
                      const SizedBox(height: SillageSizes.gap),
                      FilledButton.tonal(onPressed: onAction, child: Text(action)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
