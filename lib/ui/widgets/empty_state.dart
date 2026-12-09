import 'package:flutter/material.dart';

import '../tokens.dart';

/// Écran vide propre : une icône, un titre, une ligne d'explication, centrés.
class EmptyState extends StatelessWidget {
  /// Crée un état vide.
  const EmptyState({super.key, required this.icon, required this.title, required this.body});

  /// Icône au-dessus du titre.
  final IconData icon;

  /// Titre court.
  final String title;

  /// Une ligne d'explication.
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SillageSizes.page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: SillageSizes.emptyIcon, color: colors.primary),
            const SizedBox(height: SillageSizes.gapLarge),
            Text(
              title,
              style: text.titleLarge?.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: SillageSizes.gap),
            Text(
              body,
              style: text.bodyMedium?.copyWith(color: colors.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
