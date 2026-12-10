/// Création d'un segment : début et fin choisis par deux curseurs le long du tracé, un nom,
/// puis `SegmentRepository.create` (qui cherche les passages dans toutes les sorties du sport).
library;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../error_text.dart';
import '../format.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../tokens.dart';
import 'profile_chart.dart';
import 'track_distances.dart';
import 'track_map.dart';

/// Résultat de la création : nom et nombre de passages trouvés.
class SegmentCreated {
  /// Crée le résultat.
  const SegmentCreated(this.name, this.efforts);

  /// Nom du segment.
  final String name;

  /// Passages trouvés, toutes sorties confondues (celle-ci comprise).
  final int efforts;
}

/// Écran de création ; rend un [SegmentCreated] (ou rien si l'on revient en arrière).
class SegmentCreateScreen extends StatefulWidget {
  /// Crée l'écran pour [activity].
  const SegmentCreateScreen({super.key, required this.activity, this.mapTiles = true});

  /// Sortie d'où vient le segment.
  final Activity activity;

  /// Charger les tuiles de carte.
  final bool mapTiles;

  @override
  State<SegmentCreateScreen> createState() => _SegmentCreateScreenState();
}

class _SegmentCreateScreenState extends State<SegmentCreateScreen> {
  late final TrackDistances _track = TrackDistances(widget.activity.points);
  late RangeValues _range = RangeValues(_track.total / 3, _track.total * 2 / 3);
  late final List<(double, double?)> _profile = [
    for (var i = 0; i < widget.activity.points.length; i++)
      (_track.cumulative[i], widget.activity.points[i].ele),
  ];
  late final bool _hasElevation = _profile.any((p) => p.$2 != null);
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  int get _startIndex => _track.indexAt(_range.start);
  int get _endIndex => _track.indexAt(_range.end);

  Future<void> _create() async {
    final t = AppText.of(context);
    final segments = SillageScope.of(context).segments;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = _name.text.trim();
    setState(() => _busy = true);
    try {
      final segment = await segments.create(widget.activity, _startIndex, _endIndex, name);
      final found = await segments.efforts(segment.id);
      if (!mounted) return;
      navigator.pop(SegmentCreated(name, found.length));
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(t.segmentCreateError(errorText(t, e)))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final i0 = _startIndex, i1 = _endIndex;
    final from = _track.cumulative[i0], to = _track.cumulative[i1];
    final valid = i1 > i0 && to - from >= segmentMinLength;
    Widget figure(String label, String value) => Expanded(
      child: Column(
        children: [
          Text(label, style: text.labelMedium?.copyWith(color: colors.muted)),
          Text(
            value,
            style: figureStyle.copyWith(fontSize: SillageSizes.figureSmall, color: colors.ink),
          ),
        ],
      ),
    );
    // Pas de retour pendant la création : l'écran se ferme lui-même à la fin.
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(t.segmentCreateTitle)),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            SillageSizes.page,
            0,
            SillageSizes.page,
            SillageSizes.gapLarge,
          ),
          children: [
            SizedBox(
              height: SillageSizes.detailMap,
              child: TrackMap(
                points: widget.activity.points,
                highlight: valid ? (i0, i1) : null,
                tiles: widget.mapTiles,
              ),
            ),
            const SizedBox(height: SillageSizes.gap * 2),
            Text(t.segmentCreateHint, style: text.bodyMedium?.copyWith(color: colors.muted)),
            RangeSlider(
              values: _range,
              max: _track.total,
              labels: RangeLabels('${formatKm(from)} ${t.unitKm}', '${formatKm(to)} ${t.unitKm}'),
              onChanged: _busy ? null : (v) => setState(() => _range = v),
            ),
            Row(
              children: [
                figure(t.segmentCreateStart, '${formatKm(from)} ${t.unitKm}'),
                figure(t.segmentCreateEnd, '${formatKm(to)} ${t.unitKm}'),
                figure(t.segmentCreateLength, '${formatMeters(to - from)} ${t.unitMeters}'),
              ],
            ),
            if (_hasElevation) ...[
              const SizedBox(height: SillageSizes.gapLarge),
              ProfileChart(
                points: _profile,
                formatY: formatMeters,
                unit: t.unitMeters,
                xUnit: t.unitKm,
                minSpan: 10,
                highlight: (from, to),
              ),
            ],
            const SizedBox(height: SillageSizes.gapLarge),
            TextField(
              controller: _name,
              enabled: !_busy,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: t.segmentCreateName),
            ),
            const SizedBox(height: SillageSizes.gapLarge),
            ValueListenableBuilder(
              valueListenable: _name,
              builder: (context, value, _) => FilledButton(
                onPressed: _busy || !valid || value.text.trim().isEmpty ? null : _create,
                child: _busy
                    ? SizedBox.square(
                        dimension: SillageSizes.chipIcon,
                        child: CircularProgressIndicator(
                          strokeWidth: SillageSizes.buttonProgress,
                          color: colors.onPrimary,
                        ),
                      )
                    : Text(t.segmentCreateButton),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
