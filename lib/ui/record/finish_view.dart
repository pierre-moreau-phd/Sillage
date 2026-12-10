/// Écran Enregistrer, à la fin : résumé, nom proposé, Enregistrer ou Supprimer.
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../tokens.dart';
import 'figure.dart';

/// Fin de la sortie. [activity] null : aucun point reçu, seule la fermeture est proposée.
class FinishView extends StatefulWidget {
  /// Crée la vue.
  const FinishView({
    super.key,
    required this.activity,
    required this.snapshot,
    required this.busy,
    required this.onSave,
    required this.onDelete,
  });

  /// Activité terminée ; null sans point.
  final Activity? activity;

  /// Dernier état de l'enregistrement (mesures affichées).
  final LiveSnapshot snapshot;

  /// Vrai pendant l'enregistrement en base.
  final bool busy;

  /// Enregistrer sous ce nom.
  final ValueChanged<String> onSave;

  /// Supprimer (déjà confirmé).
  final VoidCallback onDelete;

  @override
  State<FinishView> createState() => _FinishViewState();
}

class _FinishViewState extends State<FinishView> {
  late final TextEditingController _name = TextEditingController();
  bool _named = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final a = widget.activity;
    if (!_named && a != null) {
      _name.text = proposedName(AppText.of(context), a.sport, a.start);
      _named = true;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.deleteConfirmTitle),
        content: Text(t.deleteConfirmBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelButton)),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: colors.alert),
            child: Text(t.deleteButton),
          ),
        ],
      ),
    );
    if (ok ?? false) widget.onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final a = widget.activity;
    final s = widget.snapshot;
    return Scaffold(
      appBar: AppBar(title: Text(t.finishTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(SillageSizes.page),
          children: [
            if (a == null) ...[
              Text(t.noPointsBody, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: SillageSizes.gapLarge),
              FilledButton(onPressed: widget.onDelete, child: Text(t.closeButton)),
            ] else ...[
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
                    child: Figure(
                      label: t.figureDuration,
                      value: formatSeconds(s.moving),
                      unit: '',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: SillageSizes.gapLarge),
              Row(
                children: [
                  Expanded(
                    child: showsSpeed(a.sport)
                        ? Figure(
                            label: t.figureSpeed,
                            value: formatKmh(_average(s)),
                            unit: t.unitKmh,
                          )
                        : Figure(
                            label: t.figurePace,
                            value: formatPace(switch (_average(s)) {
                              final v? when v > 0 => 1000 / v,
                              _ => null,
                            }),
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
              TextField(
                controller: _name,
                enabled: !widget.busy,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: t.nameLabel),
              ),
              const SizedBox(height: SillageSizes.gapLarge),
              FilledButton(
                onPressed: widget.busy ? null : () => widget.onSave(_name.text.trim()),
                child: Text(t.saveButton),
              ),
              const SizedBox(height: SillageSizes.gap),
              TextButton(
                onPressed: widget.busy ? null : _confirmDelete,
                style: TextButton.styleFrom(foregroundColor: colors.alert),
                child: Text(t.deleteButton),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Vitesse moyenne = distance / temps de déplacement (formule de `ActivityStats.avgSpeed`).
  /// Vitesse moyenne ; null (tiret) sans temps de déplacement (relecture S4 4.1).
  static double? _average(LiveSnapshot s) => s.moving > 0 ? s.distance / s.moving : null;
}
