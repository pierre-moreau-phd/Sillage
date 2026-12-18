/// Écran Enregistrer, avant le départ : sport, état du GPS, bouton Départ.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../../record/permissions.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/settings_button.dart';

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

  /// Place du circuit, sous le bouton Départ (position autorisée seulement).
  final Widget? circuit;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.tabRecord), actions: const [SettingsButton()]),
      body: SafeArea(
        // Défile si l'écran est trop petit (grands caractères) ; sinon, le Départ est centré.
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.all(SillageSizes.page),
                child: Column(
                  children: [
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: SillageSizes.gap,
                      runSpacing: SillageSizes.gap,
                      children: [
                        for (final s in Sport.values)
                          ChoiceChip(
                            avatar: Icon(sportIcon(s), size: SillageSizes.chipIcon),
                            label: Text(sportLabel(t, s)),
                            selected: s == sport,
                            showCheckmark: false,
                            onSelected: busy ? null : (_) => onSport(s),
                          ),
                      ],
                    ),
                    const SizedBox(height: SillageSizes.gapLarge),
                    _GpsStatus(
                      access: access,
                      fix: fix,
                      onAllow: onAllow,
                      onAppSettings: onAppSettings,
                      onLocationSettings: onLocationSettings,
                    ),
                    const Spacer(),
                    SizedBox.square(
                      dimension: SillageSizes.startButton,
                      child: FilledButton(
                        onPressed: busy || !_canStart ? null : onStart,
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          backgroundColor: colors.primary,
                          foregroundColor: colors.onPrimary,
                          textStyle: figureStyle.copyWith(fontSize: SillageSizes.figure),
                        ),
                        child: busy
                            ? CircularProgressIndicator(color: colors.onPrimary)
                            : Text(t.recordStart),
                      ),
                    ),
                    const Spacer(),
                    if (access == LocationAccess.granted) ?circuit,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Départ possible sauf si seuls les réglages peuvent débloquer la position. En position
  /// approximative, Départ redemande : Android propose alors de passer en position exacte.
  bool get _canStart =>
      access != LocationAccess.deniedForever && access != LocationAccess.serviceDisabled;
}

/// Ligne d'état du GPS, ou message d'autorisation.
class _GpsStatus extends StatelessWidget {
  const _GpsStatus({
    required this.access,
    required this.fix,
    required this.onAllow,
    required this.onAppSettings,
    required this.onLocationSettings,
  });

  final LocationAccess? access;
  final TrackPoint? fix;
  final VoidCallback onAllow, onAppSettings, onLocationSettings;

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    switch (access) {
      case null:
        return const SizedBox.shrink();
      case LocationAccess.denied:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.location_off_outlined, color: colors.muted),
            const SizedBox(width: SillageSizes.gap),
            Flexible(
              child: Text(t.gpsNotAllowed, style: text.bodyLarge?.copyWith(color: colors.muted)),
            ),
            const SizedBox(width: SillageSizes.gap),
            TextButton(onPressed: onAllow, child: Text(t.gpsAllow)),
          ],
        );
      case LocationAccess.deniedForever || LocationAccess.approximate:
        return _Notice(
          title: t.locationDeniedTitle,
          body: access == LocationAccess.approximate
              ? t.locationApproximateBody
              : t.locationDeniedBody,
          action: t.openAppSettings,
          onAction: onAppSettings,
        );
      case LocationAccess.serviceDisabled:
        return _Notice(
          title: t.locationDeniedTitle,
          body: t.locationServiceOffBody,
          action: t.openLocationSettings,
          onAction: onLocationSettings,
        );
      case LocationAccess.granted:
        final accuracy = fix?.accuracy;
        final weak = accuracy != null && accuracy > maxAccuracy;
        final label = accuracy == null
            ? t.gpsSearching
            : weak
            ? t.gpsWeak(accuracy.round())
            : t.gpsReady(accuracy.round());
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              accuracy == null ? Icons.gps_not_fixed : Icons.gps_fixed,
              color: accuracy == null || weak ? colors.muted : colors.primary,
            ),
            const SizedBox(width: SillageSizes.gap),
            Flexible(
              child: Text(label, style: text.bodyLarge?.copyWith(color: colors.ink)),
            ),
          ],
        );
    }
  }
}

/// Message bloquant avec un bouton vers les réglages.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  final String title, body, action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Icon(Icons.location_off_outlined, color: colors.alert, size: SillageSizes.emptyIcon),
        const SizedBox(height: SillageSizes.gap),
        Text(
          title,
          textAlign: TextAlign.center,
          style: text.titleMedium?.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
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
    );
  }
}
