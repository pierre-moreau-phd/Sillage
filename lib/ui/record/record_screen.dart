/// Onglet Enregistrer : avant, pendant, fin, et reprise d'une sortie interrompue.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/circuits/followed_circuit.dart';
import '../../data/settings_repository.dart';
import '../../domain/domain.dart';
import '../../record/location_source.dart';
import '../../record/permissions.dart';
import '../../record/recorder_service.dart';
import '../circuits/circuit_slot.dart';
import '../error_text.dart';
import '../l10n/app_text.dart';
import '../sport_text.dart';
import '../widgets/guarded.dart';
import 'before_view.dart';
import 'during_view.dart';
import 'finish_view.dart';
import 'gps_preview.dart';
import 'recovery_view.dart';
import 'start_permissions.dart';

enum _Phase { loading, recovery, before, during, finish }

/// Onglet Enregistrer.
class RecordScreen extends StatefulWidget {
  /// Crée l'écran ; [save] range l'activité terminée, [onSaved] reçoit son nom ensuite.
  const RecordScreen({
    super.key,
    required this.recorder,
    required this.settings,
    required this.permissions,
    required this.location,
    required this.save,
    this.followed,
    this.onSaved,
    this.active = true,
    this.mapTiles = true,
  });

  /// Enregistreur.
  final RecorderService recorder;

  /// Réglages (dernier sport).
  final SettingsRepository settings;

  /// Autorisations.
  final PermissionGate permissions;

  /// Positions (aperçu avant le départ).
  final LocationSource location;

  /// Range une activité terminée.
  final Future<void> Function(Activity a, {bool? autoPause}) save;

  /// Circuit suivi ; null : pas de circuits (tests).
  final FollowedCircuit? followed;

  /// Appelé après l'enregistrement, avec le nom de la sortie.
  final ValueChanged<String>? onSaved;

  /// Faux quand un autre onglet est affiché (l'aperçu GPS s'arrête).
  final bool active;

  /// Charger les tuiles de la carte (faux dans les tests).
  final bool mapTiles;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> with WidgetsBindingObserver {
  late final GpsPreview _preview = GpsPreview(widget.location);
  bool _loading = true, _busy = false, _visible = true, _finishing = false;
  Sport _sport = Sport.run;
  Sport? _storedSport;
  StreamSubscription<void>? _settingsChanges;
  LocationAccess? _access;
  PendingRecording? _pending;
  Activity? _finished;
  late RecorderState _state = widget.recorder.state;

  RecorderService get _recorder => widget.recorder;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _recorder.addListener(_onRecorder);
    _settingsChanges = widget.settings.changes.listen((_) => unawaited(_onSettings()));
    unawaited(_init());
  }

  /// Sport proposé changé dans les Réglages : repris s'il n'y a pas de sortie en cours.
  Future<void> _onSettings() async {
    final stored = await widget.settings.lastSport();
    if (!mounted || stored == null || stored == _storedSport) return;
    _storedSport = stored;
    if (_recorder.state == RecorderState.idle) setState(() => _sport = stored);
  }

  Future<void> _init() async {
    try {
      final sport = _storedSport = await widget.settings.lastSport();
      await widget.followed?.load();
      final pending = _recorder.pending();
      final access = await widget.permissions.checkLocation();
      if (!mounted) return;
      setState(() {
        _sport = sport ?? Sport.run;
        _pending = pending;
        _access = access;
        _loading = false;
      });
    } on Object catch (e, s) {
      // Journal ou réglages illisibles : écran Avant plutôt qu'un onglet qui tourne sans fin.
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s));
      if (mounted) setState(() => _loading = false);
    }
    _syncPreview();
  }

  @override
  void didUpdateWidget(RecordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _syncPreview();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (_visible && !_loading) {
      // Retour des réglages Android : l'accès a peut-être changé. Un refus définitif connu
      // n'est pas ramené à un simple refus (Android ne les distingue pas sans demander).
      unawaited(
        widget.permissions.checkLocation().then((access) {
          final keep = access == LocationAccess.denied && _access == LocationAccess.deniedForever;
          if (mounted && !keep) setState(() => _access = access);
          _syncPreview();
        }),
      );
    } else {
      _syncPreview();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recorder.removeListener(_onRecorder);
    unawaited(_settingsChanges?.cancel());
    _preview.dispose();
    super.dispose();
  }

  void _onRecorder() {
    if (_recorder.state == _state) return;
    _state = _recorder.state;
    // Pendant une action, la fin de l'action redessine (pas d'écran intermédiaire).
    if (_busy) return;
    setState(() {});
    _syncPreview();
  }

  _Phase get _phase {
    if (_loading) return _Phase.loading;
    if (_finishing) return _Phase.finish;
    if (_recorder.state != RecorderState.idle) return _Phase.during;
    if (_pending != null) return _Phase.recovery;
    return _Phase.before;
  }

  /// L'aperçu GPS ne tourne que sur l'écran Avant visible, position autorisée.
  void _syncPreview() {
    final shown = mounted && widget.active && _visible && !_busy;
    final wanted = shown && _phase == _Phase.before && _access == LocationAccess.granted;
    wanted ? _preview.start() : unawaited(_preview.stop());
  }

  /// Lance [action] boutons inactifs ; une erreur s'affiche avec [error].
  Future<void> _run(Future<void> Function() action, String Function(String) error) async {
    setState(() => _busy = true);
    _syncPreview();
    try {
      await action();
    } on Object catch (e) {
      if (mounted) showMessage(context, error(errorText(AppText.of(context), e)));
    } finally {
      if (mounted) setState(() => _busy = false);
      _syncPreview();
    }
  }

  Future<bool> _ensurePermissions() => askStartPermissions(context, widget.permissions, (access) {
    if (mounted) setState(() => _access = access);
  });

  Future<void> _start() => _run(() async {
    if (!await _ensurePermissions()) return;
    await widget.settings.setLastSport(_sport);
    await _preview.stop();
    await _recorder.start(_sport);
  }, AppText.of(context).startError);

  Future<void> _resumePending() => _run(() async {
    if (!await _ensurePermissions()) return;
    await _preview.stop();
    _recorder.resumePending();
    _pending = null;
  }, AppText.of(context).startError);

  void _saveAsIs() => setState(() {
    _finished = _recorder.finishPending();
    _pending = null;
    _finishing = true;
  });

  Future<void> _finish() => _run(() async {
    _finished = await _recorder.finish();
    _finishing = true;
  }, AppText.of(context).saveError);

  Future<void> _save(String name) {
    final t = AppText.of(context);
    return _run(() async {
      final a = _finished!;
      final finalName = name.isEmpty ? proposedName(t, a.sport, a.start) : name;
      await widget.save(a.copyWith(name: finalName), autoPause: _recorder.recordingAutoPause);
      await _recorder.discard();
      _finished = null;
      _finishing = false;
      widget.onSaved?.call(finalName);
    }, t.saveError);
  }

  Future<void> _delete() => _run(() async {
    await _recorder.discard();
    _finished = null;
    _finishing = false;
  }, AppText.of(context).saveError);

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _Phase.loading:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case _Phase.recovery:
        return RecoveryView(
          pending: _pending!,
          busy: _busy,
          onResume: _resumePending,
          onSaveAsIs: _saveAsIs,
        );
      case _Phase.before:
        return ListenableBuilder(
          listenable: Listenable.merge([_preview, widget.followed]),
          builder: (context, _) => BeforeView(
            sport: _sport,
            access: _access,
            fix: _preview.fix,
            busy: _busy,
            onSport: (s) => setState(() => _sport = s),
            onStart: _start,
            onAllow: () => _run(_ensurePermissions, AppText.of(context).startError),
            onAppSettings: widget.permissions.openAppSettings,
            onLocationSettings: widget.permissions.openLocationSettings,
            followed: widget.followed?.value,
            mapTiles: widget.mapTiles,
            circuit: CircuitSlot(
              followed: widget.followed,
              fix: _preview.fix,
              sport: _sport,
              onSport: (s) => setState(() => _sport = s),
              mapTiles: widget.mapTiles,
            ),
          ),
        );
      case _Phase.during:
        return DuringView(
          recorder: _recorder,
          onFinish: _finish,
          circuit: widget.followed?.value,
          mapTiles: widget.mapTiles,
        );
      case _Phase.finish:
        return FinishView(
          activity: _finished,
          snapshot: _recorder.snapshot,
          busy: _busy,
          onSave: _save,
          onDelete: _delete,
        );
    }
  }
}
