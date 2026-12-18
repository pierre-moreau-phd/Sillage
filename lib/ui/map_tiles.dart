/// Fond OpenStreetMap, commun aux cartes de l'application : tuiles adoucies et attribution.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/io_client.dart';
import 'package:http/retry.dart';

import 'l10n/app_text.dart';
import 'tokens.dart';

/// Adresse des tuiles OpenStreetMap (décision 002).
const osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Identifiant envoyé à OSM avec chaque tuile.
const osmUserAgentPackage = 'com.peetstudio.sillage';

/// Connexions simultanées au serveur de tuiles, au plus.
const osmMaxConnections = 2;

/// Source de tuiles d'une carte : un seul client HTTP, [osmMaxConnections] connexions au plus.
///
/// À créer une fois par carte (dans l'état, jamais dans `build`), puis à fermer ([close]).
///
/// Pourquoi (essai S2 sur l'émulateur) : chaque connexion commence par une recherche DNS, qui
/// occupe l'un des 32 ports d'entrées-sorties de `dart:io` jusqu'à sa réponse. Sur un réseau
/// sans Internet, ces recherches restent bloquées plusieurs minutes ; quand elles prennent les
/// 32 ports, toute lecture ou écriture de fichier asynchrone attend derrière elles
/// (« Enregistrer » ne finissait pas après une sortie). Un `TileLayer` sans fournisseur en crée
/// un, avec son propre client, à chaque reconstruction : une connexion de plus par tuile.
class OsmTiles {
  /// Ouvre le client.
  OsmTiles() : _client = IOClient(HttpClient()..maxConnectionsPerHost = osmMaxConnections);

  final IOClient _client;

  /// Fournisseur à passer au `TileLayer`.
  late final NetworkTileProvider provider = NetworkTileProvider(httpClient: RetryClient(_client));

  /// Ferme le client : le `TileLayer` ne ferme pas un client venu de l'extérieur.
  void close() => _client.close();
}

/// Couche des tuiles de [tiles], adoucies (`SillageColors.mapFilter`) pour que le tracé ressorte.
class OsmLayer extends StatelessWidget {
  /// Crée la couche ; [maxZoom] : zoom maximal demandé au serveur.
  const OsmLayer({super.key, required this.tiles, this.maxZoom = double.infinity});

  /// Source des tuiles.
  final OsmTiles tiles;

  /// Zoom maximal affiché.
  final double maxZoom;

  @override
  Widget build(BuildContext context) => ColorFiltered(
    colorFilter: SillageColors.mapFilter,
    child: TileLayer(
      urlTemplate: osmTileUrl,
      userAgentPackageName: osmUserAgentPackage,
      tileProvider: tiles.provider,
      maxZoom: maxZoom,
    ),
  );
}

/// Attribution demandée par OpenStreetMap, en bas à droite de la carte ; [bottom] : hauteur
/// couverte par un panneau.
class OsmCredit extends StatelessWidget {
  /// Crée l'attribution.
  const OsmCredit({super.key, this.bottom = 0});

  /// Hauteur à laisser libre sous l'attribution.
  final double bottom;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    child: Padding(
      padding: EdgeInsets.fromLTRB(0, 0, SillageSizes.gap, SillageSizes.gap + bottom),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: SillageColors.mapCredit,
          borderRadius: BorderRadius.circular(SillageSizes.gap),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: SillageSizes.gap, vertical: 2),
          child: Text(
            AppText.of(context).mapAttribution,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: SillageColors.light.ink),
            // Toujours entière : en grands caractères, les boutons de la carte la couvriraient.
            textScaler: TextScaler.noScaling,
          ),
        ),
      ),
    ),
  );
}
