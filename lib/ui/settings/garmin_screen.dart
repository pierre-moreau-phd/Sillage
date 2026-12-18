import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/garmin/garmin_api.dart';
import '../../data/garmin/garmin_status.dart';
import '../../domain/domain.dart';
import '../l10n/app_text.dart';
import '../services.dart';
import '../sport_text.dart';
import '../tokens.dart';
import '../widgets/guarded.dart';
import '../widgets/reload_on_changes.dart';
import 'garmin_history_tile.dart';
import 'garmin_text.dart';
import 'import_report_view.dart';

/// Réglages > Garmin : la clé personnelle (champ masqué, « Vérifier », « Retirer »), son
/// expiration, l'état de la synchro et la marche à suivre pour créer ou renouveler la clé.
/// La clé n'est jamais affichée.
class GarminScreen extends StatefulWidget {
  /// Crée l'écran.
  const GarminScreen({super.key});

  @override
  State<GarminScreen> createState() => _GarminScreenState();
}

class _GarminScreenState extends State<GarminScreen> with ReloadOnChanges {
  final _field = TextEditingController();
  bool? _hasKey;
  GarminStatus _status = const GarminStatus();
  bool _busy = false;
  String? _message;
  bool _failed = false;

  @override
  List<Stream<void>> changesOf(AppServices services) => [services.garmin.changes];

  @override
  Future<void> reload() async {
    final garmin = SillageScope.of(context).garmin;
    final hasKey = await garmin.hasKey();
    final status = await garmin.status.read();
    if (!mounted) return;
    setState(() {
      _hasKey = hasKey;
      _status = status;
    });
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  /// Nom proposé d'une sortie sans nom. Textes pris tout de suite : l'import ou la synchro
  /// continue si l'écran se ferme (relecture S4 1.5 : `AppText.of` levait sur un contexte
  /// détruit et arrêtait le lot sans rien dire).
  String Function(Activity a) _namer() {
    final t = AppText.of(context);
    return (a) => proposedName(t, a.sport, a.start);
  }

  Future<void> _verify() async {
    final services = SillageScope.of(context);
    final t = AppText.of(context);
    final typed = _field.text.trim();
    if (typed.isEmpty && _hasKey != true) {
      return _show(t.garminKeyMissing, failed: true); // essai S4, m6 : rien à vérifier
    }
    setState(() => _busy = true);
    try {
      await services.garmin.verify(typed.isEmpty ? null : typed);
      _field.clear();
      _show(t.garminVerified, failed: false);
      // Clé acceptée : premières sorties en arrière-plan.
      unawaited(services.garmin.sync(defaultName: _namer()));
    } on GarminException catch (e) {
      _show(t.garminVerifyFailed(garminErrorText(t, e.error)), failed: true);
    } on Object {
      // Coffre ou base en erreur en rangeant la clé (relecture S4 5.6).
      _show(t.garminVerifyFailed(garminErrorText(t, GarminError.local)), failed: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String message, {required bool failed}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _failed = failed;
    });
  }

  Future<void> _remove() async {
    final t = AppText.of(context);
    final garmin = SillageScope.of(context).garmin;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.garminRemoveTitle),
        content: Text(t.garminRemoveBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.garminCancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(t.garminRemove)),
        ],
      ),
    );
    if (sure != true) return;
    await garmin.removeKey();
    if (mounted) setState(() => _message = null);
  }

  Future<void> _pickExpiry() async {
    final garmin = SillageScope.of(context).garmin;
    final now = DateTime.now();
    final first = DateTime(now.year - 1), last = DateTime(now.year + 2);
    final saved = _status.keyExpiry?.toLocal() ?? now;
    final day = await showDatePicker(
      context: context,
      // Date rangée hors des bornes : ramenée dedans, sinon assertion (relecture S4 5.13).
      initialDate: saved.isBefore(first) ? first : (saved.isAfter(last) ? last : saved),
      firstDate: first,
      lastDate: last,
    );
    if (day != null) await garmin.setKeyExpiry(day.toUtc());
  }

  Future<void> _syncNow() async {
    final t = AppText.of(context);
    final result = await SillageScope.of(context).garmin.sync(defaultName: _namer());
    if (!mounted) return;
    final text = garminResultText(t, result, asked: true);
    if (text != null) showGarminMessage(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppText.of(context);
    final colors = SillageColors.of(context);
    final text = Theme.of(context).textTheme;
    final garmin = SillageScope.of(context).garmin;
    final hasKey = _hasKey;
    const padding = EdgeInsets.symmetric(horizontal: SillageSizes.page);
    if (hasKey == null) return Scaffold(appBar: AppBar(title: Text(t.garminTitle)));
    final expiry = _status.keyExpiry;
    final soon = expiry != null && expiry.difference(DateTime.now()) <= const Duration(days: 14);
    final message = _message;
    final s = _status;
    return Scaffold(
      appBar: AppBar(title: Text(t.garminTitle)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: SillageSizes.gap),
        children: [
          Padding(
            padding: padding,
            child: Text(t.garminIntro, style: text.bodyMedium?.copyWith(color: colors.muted)),
          ),
          if (hasKey)
            ListTile(
              contentPadding: padding,
              leading: Icon(Icons.lock_outline, color: colors.primary),
              title: Text(t.garminKeyStored),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SillageSizes.page,
              SillageSizes.gap,
              SillageSizes.page,
              0,
            ),
            child: TextField(
              key: const ValueKey('garmin-key'),
              controller: _field,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: hasKey ? t.garminKeyNewLabel : t.garminKeyLabel,
              ),
              onSubmitted: (_) => unawaited(_verify()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(SillageSizes.page),
            child: Wrap(
              spacing: SillageSizes.gap,
              children: [
                FilledButton(
                  onPressed: _busy ? null : () => unawaited(_verify()),
                  child: Text(t.garminVerify),
                ),
                if (hasKey)
                  TextButton(
                    onPressed: _busy ? null : () => runGuarded(context, _remove),
                    child: Text(t.garminRemove),
                  ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (message != null)
            Padding(
              padding: padding,
              child: Text(
                message,
                style: text.bodyMedium?.copyWith(color: _failed ? colors.alert : colors.primary),
              ),
            ),
          if (hasKey) ...[
            const Divider(),
            ListTile(
              contentPadding: padding,
              leading: Icon(Icons.event_outlined, color: soon ? colors.alert : colors.primary),
              title: Text(
                expiry == null
                    ? t.garminExpiryUnknown
                    : expiry.isBefore(DateTime.now())
                    ? t.garminExpired(garminDay(expiry))
                    : t.garminExpiry(garminDay(expiry)),
                style: soon ? TextStyle(color: colors.alert) : null,
              ),
              subtitle: Text(
                expiry == null
                    ? t.garminExpiryUnknownBody
                    : s.keyExpiryFromApi
                    ? t.garminExpiryFromApi
                    : t.garminExpiryFromUser,
              ),
              onTap: s.keyExpiryFromApi ? null : () => runGuarded(context, _pickExpiry),
            ),
            ListTile(
              contentPadding: padding,
              leading: Icon(Icons.sync, color: colors.primary),
              title: Text(garminStatusLine(t, s, running: garmin.running)),
              subtitle: s.noTrack + s.failed == 0
                  ? null
                  : Text(
                      [
                        if (s.noTrack > 0) t.garminStatusNoTrack(s.noTrack),
                        if (s.failed > 0) t.garminStatusFailed(s.failed),
                      ].join(' · '),
                    ),
              trailing: IconButton(
                tooltip: t.garminSyncNow,
                icon: const Icon(Icons.refresh),
                onPressed: garmin.running || garmin.history.running
                    ? null
                    : () => runGuarded(context, _syncNow),
              ),
            ),
            GarminHistoryTile(status: s, defaultName: _namer()),
            for (final issue in garmin.lastIssues)
              ListTile(
                contentPadding: padding,
                dense: true,
                title: Text(importIssueLabel(t, issue)),
                subtitle: Text(importIssueText(t, issue)),
              ),
          ],
          const Divider(),
          ExpansionTile(
            tilePadding: padding,
            childrenPadding: const EdgeInsets.fromLTRB(
              SillageSizes.page,
              0,
              SillageSizes.page,
              SillageSizes.page,
            ),
            initiallyExpanded: !hasKey || soon || s.error == GarminError.keyRefused,
            title: Text(t.garminHowTo),
            children: [
              SelectableText(
                t.garminHowToSteps,
                style: text.bodyMedium?.copyWith(color: colors.ink),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
