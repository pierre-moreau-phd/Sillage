/// Libellés, icônes et partage des circuits.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../settings/file_actions.dart';

/// Icône du type.
IconData circuitIcon(CircuitKind kind) => switch (kind) {
  CircuitKind.run => Icons.directions_run,
  CircuitKind.trail => Icons.forest_outlined,
  CircuitKind.road => Icons.directions_bike,
  CircuitKind.gravel => Icons.terrain,
  CircuitKind.walk => Icons.directions_walk,
  CircuitKind.hike => Icons.hiking,
};

/// Distance d'un circuit en km, une décimale.
String circuitKm(Circuit c) => formatDecimal(c.distance / 1000);

/// Chiffres d'un circuit : dénivelé, chemins, part repassée (les inconnus sont omis).
String circuitFigures(AppText t, Circuit c) => [
  if (c.gain != null) t.circuitGain(formatMeters(c.gain)),
  if (c.paths case final paths?) t.circuitPaths((paths * 100).round()),
  if ((c.repeated * 100).round() case final percent when percent > 0) t.circuitRepeated(percent),
].join(' · ');

/// Tracé d'un circuit pour les cartes.
List<LatLng> circuitLine(Circuit c) => [for (final p in c.points) LatLng(p.lat, p.lon)];

/// Écrit le circuit en GPX dans le dossier temporaire, puis ouvre le partage d'Android.
Future<void> shareCircuit(AppText t, FileActions files, Circuit c) async {
  final name = t.circuitName(t.circuitKind(c.kind.name), circuitKm(c));
  final dir = Directory('${(await files.tempDir()).path}/export')..createSync(recursive: true);
  final file = File('${dir.path}/circuit-${c.kind.name}-${(c.distance / 1000).round()}km.gpx')
    ..writeAsStringSync(circuitToGpx(c, name), flush: true);
  // Pas attendu : un partage vers Sillage lui-même ne finit jamais (essai S4, M4).
  files.share(file).ignore();
}
